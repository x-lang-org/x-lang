// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/context.go
module types2

import bytes
import fmt
import strconv
import strings
import sync

// A Context is an opaque type checking context. It may be used to share
// identical type instances across type-checked packages or calls to
// Instantiate. Contexts are safe for concurrent use.
// The use of a shared context does not guarantee that identical instances are
// deduplicated in all cases.
export struct Context {
    mu: sync::Mutex,
    type_map: {string: [CtxtEntry]},
    next_id: integer,
    origin_i_ds: {Type: integer},
}

struct CtxtEntry {
    orig: Type,
    targs: [Type],
    instance: Type,
}

// new_context creates a new Context.
export function new_context() -> &Context {
    return &Context { type_map: ({string: [CtxtEntry]})::new(), origin_i_ds: ({Type: integer})::new() }
}

// Context.instance_hash returns a string representation of typ instantiated with targs.
// The hash should be a perfect hash, though out of caution the type checker
// does not assume this. The result is guaranteed to not contain blanks.
function (mutable ctxt: &Context).instance_hash(orig: Type, targs: [Type]) -> string {
    assert(ctxt != nil)
    assert(orig != nil)
    let mutable buf = bytes::Buffer {}
    let mutable h = new_type_hasher(&buf, ctxt)
    h.string(strconv::itoa(ctxt.get_id(orig)))
    h.typ(orig)
    if targs.length() > 0 {
        h.type_list(targs)
    }
    return strings::replace_all(buf.string(), " ", "#")
}

// Context.lookup returns an existing instantiation of orig with targs, if it exists.
// Otherwise, it returns nil.
function (mutable ctxt: &Context).lookup(h: string, orig: Type, targs: [Type]) -> Type {
    ctxt.mu.lock()
    defer ctxt.mu.unlock()
    for e in ctxt.type_map[h] {
        if identical_instance(orig, targs, e.orig, e.targs) {
            return e.instance
        }
        if DEBUG {
            panic(fmt::sprintf("non-identical instances: (orig: %s, targs: %v) and %s", orig, targs, e.instance))
        }
    }
    return nil
}

// Context.update de-duplicates inst against previously seen types with the hash h.
// If an identical type is found with the type hash h, the previously seen
// type is returned. Otherwise, inst is returned, and recorded in the Context
// for the hash h.
function (mutable ctxt: &Context).update(h: string, orig: Type, targs: [Type], inst: Type) -> Type {
    assert(inst != nil)
    ctxt.mu.lock()
    defer ctxt.mu.unlock()
    for e in ctxt.type_map[h] {
        if inst == nil or identical(inst, e.instance) {
            return e.instance
        }
        if DEBUG {
            panic(fmt::sprintf("%s and %s are not identical", inst, e.instance))
        }
    }
    ctxt.type_map[h] = ctxt.type_map[h].appending(CtxtEntry { orig: orig, targs: targs, instance: inst })
    return inst
}

// Context.get_id returns a unique ID for the type t.
function (mutable ctxt: &Context).get_id(t: Type) -> integer {
    ctxt.mu.lock()
    defer ctxt.mu.unlock()
    let (mutable id, ok) = ctxt.origin_i_ds[t]
    if not ok {
        id = ctxt.next_id
        ctxt.origin_i_ds[t] = id
        ctxt.next_id += 1
    }
    return id
}
