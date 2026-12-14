// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/alias.go
module types2

import cmd.compile.internal.syntax

// An Alias represents an alias type.
// Alias types are created by alias declarations such as:
// type A = int
// The type on the right-hand side of the declaration can be accessed
// using `Alias.rhs`. This type may itself be an alias.
// Call `unalias` to obtain the first non-alias type in a chain of
// alias type declarations.
// Like a defined (`Named`) type, an alias type has a name.
// Use the `Alias.obj` method to access its `TypeName` object.
export struct Alias {
    obj_field: &TypeName,
    orig: &Alias,
    tparams: &TypeParamList,
    targs: &TypeList,
    from_rhs: Type,
    actual: Type,
}

// new_alias creates a new Alias type with the given type name and rhs.
// If rhs is nil, the alias is incomplete.
export function new_alias(obj: &TypeName, rhs: Type) -> &Alias {
    let mutable alias = (nil as &Checker).new_alias(obj, rhs)
    alias.cleanup()
    return alias
}

// Alias.obj returns the type name for the declaration defining the alias type a.
// For instantiated types, this is same as the type name of the origin type.
export function (a: &Alias).obj() -> &TypeName {
    return a.orig.obj_field
}

export function (a: &Alias).string() -> string {
    return type_string(a, nil)
}

// Alias.underlying returns the [underlying type] of the alias type a, which is the
// underlying type of the aliased type. Underlying types are never Named,
// TypeParam, or Alias types.
// [underlying type]: https://go.dev/ref/spec#Underlying_types.
export function (a: &Alias).underlying() -> Type {
    return unalias_inner(a).underlying()
}

// Alias.origin returns the generic Alias type of which a is an instance.
// If a is not an instance of a generic alias, Origin returns a.
export function (a: &Alias).origin() -> &Alias {
    return a.orig
}

// Alias.type_params returns the type parameters of the alias type a, or nil.
// A generic Alias and its instances have the same type parameters.
export function (a: &Alias).type_params() -> &TypeParamList {
    return a.tparams
}

// Alias.set_type_params sets the type parameters of the alias type a.
// The alias a must not have type arguments.
export function (mutable a: &Alias).set_type_params(tparams: [&TypeParam]) {
    assert(a.targs == nil)
    a.tparams = bind_t_params(tparams)
}

// Alias.type_args returns the type arguments used to instantiate the Alias type.
// If a is not an instance of a generic alias, the result is nil.
export function (a: &Alias).type_args() -> &TypeList {
    return a.targs
}

// Alias.rhs returns the type R on the right-hand side of an alias
// declaration "type A = R", which may be another alias.
export function (a: &Alias).rhs() -> Type {
    return a.from_rhs
}

// unalias returns t if it is not an alias type;
// otherwise it follows t's alias chain until it
// reaches a non-alias type which is then returned.
// Consequently, the result is never an alias type.
// Returns nil if the alias is incomplete.
export function unalias(t: Type) -> Type {
    {
        let (a0, _) = try_as<&Alias>(t)
        if a0 != nil {
            return unalias_inner(a0)
        }
    }
    return t
}

function unalias_inner(mutable a0: &Alias) -> Type {
    if a0.actual != nil {
        return a0.actual
    }
    let mutable t: Type = nil
    {
        let mutable a = a0
        while a != nil {
            t = a.from_rhs
            (a, _) = try_as<&Alias>(t)
        }
    }
    a0.actual = t
    return t
}

// as_named returns t as *Named if that is t's
// actual type. It returns nil otherwise.
function as_named(t: Type) -> &Named {
    let (n, _) = try_as<&Named>(unalias(t))
    return n
}

// Checker.new_alias creates a new Alias type with the given type name and rhs.
// If rhs is nil, the alias is incomplete.
function (mutable check: &Checker).new_alias(mutable obj: &TypeName, rhs: Type) -> &Alias {
    let mutable a = &Alias {}
    a.obj_field = obj
    a.orig = a
    a.from_rhs = rhs
    if obj.object.typ == nil {
        obj.object.typ = a
    }
    if check != nil {
        check.needs_cleanup(a)
    }
    return a
}

// Checker.new_alias_instance creates a new alias instance for the given origin and type
// arguments, recording pos as the position of its synthetic object (for error
// reporting).
function (mutable check: &Checker).new_alias_instance(pos: syntax::Pos, mutable orig: &Alias, targs: [Type], expanding: &Named, ctxt: &Context) -> &Alias {
    assert(targs.length() > 0)
    let obj = new_type_name(pos, orig.obj_field.object.pkg_field, orig.obj_field.object.name_field, nil)
    let rhs = check.subst(pos, orig.from_rhs, make_subst_map(orig.type_params().list(), targs), expanding, ctxt)
    let mutable res = check.new_alias(obj, rhs)
    res.orig = orig
    res.tparams = orig.tparams
    res.targs = new_type_list(targs)
    return res
}

function (a: &Alias).cleanup() {
    unalias_inner(a)
}
