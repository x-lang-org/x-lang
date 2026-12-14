// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/typeparam.go
module types2

import sync.atomic

// Note: This is a uint32 rather than a uint64 because the
// respective 64 bit atomic instructions are not available
// on all platforms.
let mutable last_id = atomic::Uint32 {}

// next_id returns a value increasing monotonically by 1 with
// each call, starting with 1. It may be called concurrently.
function next_id() -> uint64 {
    return last_id.add(1) as uint64
}

// A TypeParam represents the type of a type parameter in a generic declaration.
// A TypeParam has a name; use the `TypeParam.obj` method to access
// its `TypeName` object.
export struct TypeParam {
    check: &Checker,
    id: uint64,
    obj_field: &TypeName,
    index_field: integer,
    bound: Type,
}

// new_type_param returns a new TypeParam. Type parameters may be set on a Named
// type by calling SetTypeParams. Setting a type parameter on more than one type
// will result in a panic.
// The constraint argument can be nil, and set later via SetConstraint. If the
// constraint is non-nil, it must be fully defined.
export function new_type_param(obj: &TypeName, constraint: Type) -> &TypeParam {
    return (nil as &Checker).new_type_param(obj, constraint)
}

// check may be nil
function (mutable check: &Checker).new_type_param(mutable obj: &TypeName, constraint: Type) -> &TypeParam {
    let mutable id = next_id()
    if check != nil {
        check.next_id += 1
        id = check.next_id
    }
    let mutable typ = &TypeParam { check: check, id: id, obj_field: obj, index_field: -1, bound: constraint }
    if obj.object.typ == nil {
        obj.object.typ = typ
    }
    if check != nil {
        check.needs_cleanup(typ)
    } else if constraint != nil {
        typ.iface()
    }
    return typ
}

// TypeParam.obj returns the type name for the type parameter t.
export function (t: &TypeParam).obj() -> &TypeName {
    return t.obj_field
}

// TypeParam.index returns the index of the type param within its param list, or -1 if
// the type parameter has not yet been bound to a type.
export function (t: &TypeParam).index() -> integer {
    return t.index_field
}

// TypeParam.constraint returns the type constraint specified for t.
export function (t: &TypeParam).constraint() -> Type {
    return t.bound
}

// TypeParam.set_constraint sets the type constraint for t.
// It must be called by users of NewTypeParam after the bound's underlying is
// fully defined, and before using the type parameter in any way other than to
// form other types. Once SetConstraint returns the receiver, t is safe for
// concurrent use.
export function (mutable t: &TypeParam).set_constraint(bound: Type) {
    if bound == nil {
        panic("nil constraint")
    }
    t.bound = bound
    t.iface()
}

// TypeParam.underlying returns the [underlying type] of the type parameter t, which is
// the underlying type of its constraint. This type is always an interface.
// [underlying type]: https://go.dev/ref/spec#Underlying_types.
export function (mutable t: &TypeParam).underlying() -> Type {
    return t.iface()
}

export function (t: &TypeParam).string() -> string {
    return type_string(t, nil)
}

function (mutable t: &TypeParam).cleanup() {
    t.iface()
    t.check = nil
}

// TypeParam.iface returns the constraint interface of t.
function (mutable t: &TypeParam).iface() -> &Interface {
    let bound = t.bound
    let mutable ityp: &Interface = nil
    when bound.underlying() is {
        &Basic as u => {
            if not is_valid(u) {
                return &empty_interface
            }
        }
        &Interface as u => {
            if is_type_param(bound) {
                return &empty_interface
            }
            ityp = u
        }
    }
    if ityp == nil {
        ityp = new_interface_type(nil, [bound])
        ityp.implicit = true
        t.bound = ityp
    }
    if ityp.tset == nil {
        let mutable pos = t.obj_field.object.pos_field
        {
            let n = as_named(bound)
            if n != nil {
                pos = n.obj_field.object.pos_field
            }
        }
        compute_interface_type_set(t.check, pos, ityp)
    }
    return ityp
}

// TypeParam.is calls f with the specific type terms of t's constraint and reports whether
// all calls to f returned true. If there are no specific terms, is
// returns the result of f(nil).
function (mutable t: &TypeParam).is(f: (&Term_inner) -> boolean) -> boolean {
    return t.iface().type_set().is(f)
}

// TypeParam.typeset reports whether f(t, y) is true for all (type/underlying type) pairs of the
// specific type terms of t's constraint.
// If there are no specific terms, typeset returns f(nil, nil).
// In any case, typeset is guaranteed to call f at least once.
function (mutable t: &TypeParam).typeset(f: (Type, Type) -> boolean) -> boolean {
    return t.iface().type_set().all(f)
}
