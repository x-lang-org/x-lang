// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements Scopes.

// Translated from go1.27.5 src/cmd/compile/internal/types2/scope.go
module types2

import cmd.compile.internal.syntax
import fmt
import io
import slices
import strings
import sync

// A Scope maintains a set of objects and links to its containing
// (parent) and contained (children) scopes. Objects may be inserted
// and looked up by name. The zero value for Scope is a ready-to-use
// empty scope.
export struct Scope {
    parent_field: &Scope,
    children: [&Scope],
    number: integer,
    elems: {string: Object},
    pos: syntax::Pos,
    end: syntax::Pos,
    comment_field: string,
    is_func: boolean,
}

// new_scope returns a new, empty scope contained in the given parent
// scope, if any. The comment is for debugging only.
export function new_scope(mutable parent: &Scope, pos: syntax::Pos, end: syntax::Pos, comment: string) -> &Scope {
    let mutable s = &Scope {
        parent_field: parent,
        children: nil,
        number: 0,
        elems: nil,
        pos: pos,
        end: end,
        comment_field: comment,
        is_func: false,
    }
    if parent != nil and parent != universe {
        parent.children = parent.children.appending(s)
        s.number = parent.children.length()
    }
    return s
}

// Scope.parent returns the scope's containing (parent) scope.
export function (s: &Scope).parent() -> &Scope {
    return s.parent_field
}

// Scope.len returns the number of scope elements.
export function (s: &Scope).len() -> integer {
    return s.elems.length()
}

// Scope.names returns the scope's element names in sorted order.
export function (s: &Scope).names() -> [string] {
    let mutable names = ([string])::with_length(s.elems.length())
    let mutable i = 0
    for name in s.elems.keys() {
        names[i] = name
        i += 1
    }
    slices::sort(names)
    return names
}

// Scope.num_children returns the number of scopes nested in s.
export function (s: &Scope).num_children() -> integer {
    return s.children.length()
}

// Scope.child returns the i'th child scope for 0 <= i < NumChildren().
export function (s: &Scope).child(i: integer) -> &Scope {
    return s.children[i]
}

// Scope.lookup returns the object in scope s with the given name if such an
// object exists; otherwise the result is nil.
export function (s: &Scope).lookup(name: string) -> Object {
    return resolve(name, s.elems[name])
}

// Scope.lookup_ignoring_case returns the objects in scope s whose names match
// the given name ignoring case. If exported is set, only exported names
// are returned.
function (mutable s: &Scope).lookup_ignoring_case(name: string, exported: boolean) -> [Object] {
    let mutable matches: [Object] = nil
    for n in s.names() {
        if strings::equal_fold(n, name) {
            {
                let obj = s.lookup(n)
                if obj != nil and (not exported or obj.exported()) {
                    matches = matches.appending(obj)
                }
            }
        }
    }
    return matches
}

// Scope.insert attempts to insert an object obj into scope s.
// If s already contains an alternative object alt with
// the same name, Insert leaves s unchanged and returns alt.
// Otherwise it inserts obj, sets the object's parent scope
// if not already set, and returns nil.
export function (mutable s: &Scope).insert(obj: Object) -> Object {
    let name = obj.name()
    {
        let alt = s.lookup(name)
        if alt != nil {
            return alt
        }
    }
    s.insert_inner(name, obj)
    if obj.parent() == nil {
        obj.set_parent(s)
    }
    return nil
}

// Scope.insert_lazy is like Insert, but allows deferring construction of the
// inserted object until it's accessed with Lookup. The Object
// returned by resolve must have the same name as given to InsertLazy.
// If s already contains an alternative object with the same name,
// InsertLazy leaves s unchanged and returns false. Otherwise it
// records the binding and returns true. The object's parent scope
// will be set to s after resolve is called.
export function (mutable s: &Scope).insert_lazy(name: string, resolve: () -> Object) -> boolean {
    if s.elems[name] != nil {
        return false
    }
    s.insert_inner(name, &LazyObject { parent_field: s, resolve: resolve })
    return true
}

function (mutable s: &Scope).insert_inner(name: string, obj: Object) {
    if s.elems == nil {
        s.elems = ({string: Object})::new()
    }
    s.elems[name] = obj
}

// Scope.write_to writes a string representation of the scope to w,
// with the scope elements sorted by name.
// The level of indentation is controlled by n >= 0, with
// n == 0 for no indentation.
// If recurse is set, it also writes nested (children) scopes.
export function (mutable s: &Scope).write_to(w: io::Writer, n: integer, recurse: boolean) {
    const IND = ".  "
    let indn = strings::repeat(IND, n)
    fmt::fprintf(w, "%s%s scope %p {\n", indn, s.comment_field, s)
    let indn1 = indn + IND
    for name in s.names() {
        fmt::fprintf(w, "%s%s\n", indn1, s.lookup(name))
    }
    if recurse {
        for s in s.children {
            s.write_to(w, n + 1, recurse)
        }
    }
    fmt::fprintf(w, "%s}\n", indn)
}

// Scope.string returns a string representation of the scope, for debugging.
export function (mutable s: &Scope).string() -> string {
    let mutable buf = strings::Builder {}
    s.write_to(&buf, 0, false)
    return buf.string()
}

// A lazyObject represents an imported Object that has not been fully
// resolved yet by its importer.
struct LazyObject {
    parent_field: &Scope,
    resolve: () -> Object,
    obj: Object,
    once: sync::Once,
}

// resolve returns the Object represented by obj, resolving lazy
// objects as appropriate.
function resolve(name: string, mutable obj: Object) -> Object {
    {
        let (mutable lazy, ok) = try_as<&LazyObject>(obj)
        if ok {
            lazy.once.do(function() {
                let obj = lazy.resolve()
                {
                    let (_, ok) = try_as<&LazyObject>(obj)
                    if ok {
                        panic("recursive lazy object")
                    }
                }
                if obj.name() != name {
                    panic("lazy object has unexpected name")
                }
                if obj.parent() == nil {
                    obj.set_parent(lazy.parent_field)
                }
                lazy.obj = obj
            })
            obj = lazy.obj
        }
    }
    return obj
}

// stub implementations so *lazyObject implements Object and we can
// store them directly into Scope.elems.
export function (&LazyObject).parent() -> &Scope {
    panic("unreachable")
}

export function (&LazyObject).pos() -> syntax::Pos {
    panic("unreachable")
}

export function (&LazyObject).pkg() -> &Package {
    panic("unreachable")
}

export function (&LazyObject).name() -> string {
    panic("unreachable")
}

export function (&LazyObject).type() -> Type {
    panic("unreachable")
}

export function (&LazyObject).exported() -> boolean {
    panic("unreachable")
}

export function (&LazyObject).set_exported(_: boolean) {
    panic("unreachable")
}

export function (&LazyObject).set_export_flag(_: uint8) {
    panic("unreachable")
}

export function (&LazyObject).id() -> string {
    panic("unreachable")
}

export function (&LazyObject).string() -> string {
    panic("unreachable")
}

function (&LazyObject).order() -> uint32 {
    panic("unreachable")
}

function (&LazyObject).set_type(_: Type) {
    panic("unreachable")
}

function (&LazyObject).set_order(_: uint32) {
    panic("unreachable")
}

function (&LazyObject).set_parent(_: &Scope) {
    panic("unreachable")
}

function (&LazyObject).same_id(_: &Package, _: string, _: boolean) -> boolean {
    panic("unreachable")
}

function (&LazyObject).scope_pos() -> syntax::Pos {
    panic("unreachable")
}

function (&LazyObject).set_scope_pos(_: syntax::Pos) {
    panic("unreachable")
}
