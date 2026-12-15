// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements method sets.

// X 0.0.1 — src/go/types/methodset.x
module types

import fmt
import sort
import strings

// A MethodSet is an ordered set of concrete or abstract (interface) methods;
// a method is a `METHOD_VAL` selection, and they are ordered by ascending m.Obj().Id().
// The zero value for a MethodSet is a ready-to-use empty method set.
export struct MethodSet {
    list: [&Selection],
}

export function (mutable s: &MethodSet).string() -> string {
    if s.len() == 0 {
        return "MethodSet {}"
    }
    let mutable buf = strings::Builder {}
    fmt::fprintln(&buf, "MethodSet {")
    for f in s.list {
        fmt::fprintf(&buf, "\t%s\n", f)
    }
    fmt::fprintln(&buf, "}")
    return buf.string()
}

// MethodSet.len returns the number of methods in s.
export function (s: &MethodSet).len() -> integer {
    return s.list.length()
}

// MethodSet.at returns the i'th method in s for 0 <= i < s.Len().
export function (s: &MethodSet).at(i: integer) -> &Selection {
    return s.list[i]
}

// MethodSet.lookup returns the method with matching package and name, or nil if not found.
export function (mutable s: &MethodSet).lookup(pkg: &Package, name: string) -> &Selection {
    if s.len() == 0 {
        return nil
    }
    let key = id(pkg, name)
    let i = sort::search(s.list.length(), function(i: integer) -> boolean {
        let m = s.list[i]
        return m.obj_field.id() >= key
    })
    if i < s.list.length() {
        let m = s.list[i]
        if m.obj_field.id() == key {
            return m
        }
    }
    // X explicit export states allow lowercase exported methods whose
    // id is the bare name; lookup by name and visibility as fallback.
    for m in s.list {
        let obj = m.obj_field
        if obj.name() == name {
            if obj.exported() or same_pkg(obj.pkg(), pkg) {
                return m
            }
        }
    }
    return nil
}

// Shared empty method set.
let mutable empty_method_set: MethodSet

// new_method_set returns the method set for the given type T.
// It always returns a non-nil method set, even if it is empty.
export function new_method_set(t_1: Type) -> &MethodSet {
    {
        let t = as_named(t_1)
        if t != nil and is_pointer(t) {
            return &empty_method_set
        }
    }
    let mutable base: MethodSet_inner = nil
    let (typ, is_ptr) = deref(t_1)
    if is_ptr and is_interface(typ) {
        return &empty_method_set
    }
    let mutable current: [EmbeddedType] = [EmbeddedType { typ: typ, index: nil, indirect: is_ptr, multiples: false }]
    let mutable seen = InstanceLookup {}
    while current.length() > 0 {
        let mutable next: [EmbeddedType] = nil
        let mutable fset: {string: boolean} = nil
        let mutable mset: MethodSet_inner = nil
        for e in current {
            let typ = e.typ
            {
                let mutable named = as_named(typ)
                if named != nil {
                    {
                        let alt = seen.lookup(named)
                        if alt != nil {
                            continue
                        }
                    }
                    seen.add(named)
                    {
                        let mutable i = 0
                        while i < named.num_methods() {
                            mset = mset.add_one(named.method(i), concat(e.index, i), e.indirect, e.multiples)
                            i += 1
                        }
                    }
                }
            }
            when typ.underlying() is {
                &Struct as t => {
                    for (i, f) in t.fields_field {
                        if fset == nil {
                            fset = ({string: boolean})::new()
                        }
                        fset[f.object.id()] = true
                        if f.embedded_field {
                            let (typ, is_ptr) = deref(f.object.typ)
                            next = next.appending(EmbeddedType { typ: typ, index: concat(e.index, i), indirect: e.indirect or is_ptr, multiples: e.multiples })
                        }
                    }
                }
                &Interface as t => {
                    mset = mset.add(t.type_set().methods, e.index, true, e.multiples)
                }
            }
        }
        for (k, m) in mset {
            {
                let (_, found) = base[k]
                if not found {
                    if fset[k] {
                        m = nil
                    }
                    if base == nil {
                        base = MethodSet_inner::new()
                    }
                    base[k] = m
                }
            }
        }
        for k in fset.keys() {
            {
                let (_, found) = base[k]
                if not found {
                    if base == nil {
                        base = MethodSet_inner::new()
                    }
                    base[k] = nil
                }
            }
        }
        current = consolidate_multiples(next)
    }
    if base.length() == 0 {
        return &empty_method_set
    }
    let mutable list: [&Selection] = nil
    for (_, m) in base {
        if m != nil {
            m.recv_field = t_1
            list = list.appending(m)
        }
    }
    sort::slice(list, function(i: integer, j: integer) -> boolean {
        return list[i].obj_field.id() < list[j].obj_field.id()
    })
    return &MethodSet { list: list }
}

// A methodSet is a set of methods and name collisions.
// A collision indicates that multiple methods with the
// same unique id, or a field with that id appeared.
type MethodSet_inner = {string: &Selection}

// Add adds all functions in list to the method set s.
// If multiples is set, every function in list appears multiple times
// and is treated as a collision.
function (mutable s: MethodSet_inner).add(list: [&Func], index: [integer], indirect: boolean, multiples: boolean) -> MethodSet_inner {
    if list.length() == 0 {
        return s
    }
    for (i, f) in list {
        s = s.add_one(f, concat(index, i), indirect, multiples)
    }
    return s
}

function (mutable s: MethodSet_inner).add_one(mutable f: &Func, index: [integer], indirect: boolean, multiples: boolean) -> MethodSet_inner {
    if s == nil {
        s = MethodSet_inner::new()
    }
    let key = f.object.id()
    if not multiples {
        {
            let (_, found) = s[key]
            if not found and (indirect or not f.has_ptr_recv()) {
                s[key] = &Selection { kind_field: METHOD_VAL, recv_field: nil, obj_field: f, index_field: index, indirect_field: indirect }
                return s
            }
        }
    }
    s[key] = nil
    return s
}
