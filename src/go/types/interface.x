// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/interface.go
module types

import go.ast
import go.token
import internal.types.errors as .

// An Interface represents an interface type.
export struct Interface {
    check: &Checker,
    methods_field: [&Func],
    embeddeds: [Type],
    embed_pos: &[token::Pos],
    implicit: boolean,
    complete_field: boolean,
    tset: &TypeSet,
}

// Interface.type_set returns the type set for interface t.
function (t: &Interface).type_set() -> &TypeSet {
    return compute_interface_type_set(t.check, nopos, t)
}

// empty_interface represents the empty (completed) interface
let mutable empty_interface = Interface { complete_field: true, tset: &top_type_set }

// new_interface returns a new interface for the given methods and embedded types.
// NewInterface takes ownership of the provided methods and may modify their types
// by setting missing receivers.
// Deprecated: Use NewInterfaceType instead which allows arbitrary embedded types.
export function new_interface(methods: [&Func], embeddeds: [&Named]) -> &Interface {
    let mutable tnames = ([Type])::with_length(embeddeds.length())
    for (i, t) in embeddeds {
        tnames[i] = t
    }
    return new_interface_type(methods, tnames)
}

// new_interface_type returns a new interface for the given methods and embedded
// types. NewInterfaceType takes ownership of the provided methods and may
// modify their types by setting missing receivers.
// To avoid race conditions, the interface's type set should be computed before
// concurrent use of the interface, by explicitly calling Complete.
export function new_interface_type(methods: [&Func], embeddeds: [Type]) -> &Interface {
    if methods.length() == 0 and embeddeds.length() == 0 {
        return &empty_interface
    }
    let mutable typ = (nil as &Checker).new_interface()
    for m in methods {
        {
            let mutable sig = assert_as<&Signature>(m.object.typ)
            if sig.recv_field == nil {
                sig.recv_field = new_var_inner(RECV_VAR, m.object.pos_field, m.object.pkg_field, "", typ)
            }
        }
    }
    sort_methods(methods)
    typ.methods_field = methods
    typ.embeddeds = embeddeds
    typ.complete_field = true
    return typ
}

// check may be nil
function (mutable check: &Checker).new_interface() -> &Interface {
    let typ = &Interface { check: check }
    if check != nil {
        check.needs_cleanup(typ)
    }
    return typ
}

// Interface.mark_implicit marks the interface t as implicit, meaning this interface
// corresponds to a constraint literal such as ~T or A|B without explicit
// interface embedding. MarkImplicit should be called before any concurrent use
// of implicit interfaces.
export function (mutable t: &Interface).mark_implicit() {
    t.implicit = true
}

// Interface.num_explicit_methods returns the number of explicitly declared methods of interface t.
export function (t: &Interface).num_explicit_methods() -> integer {
    return t.methods_field.length()
}

// Interface.explicit_method returns the i'th explicitly declared method of interface t for 0 <= i < t.NumExplicitMethods().
// The methods are ordered by their unique `id`.
export function (t: &Interface).explicit_method(i: integer) -> &Func {
    return t.methods_field[i]
}

// Interface.num_embeddeds returns the number of embedded types in interface t.
export function (t: &Interface).num_embeddeds() -> integer {
    return t.embeddeds.length()
}

// Interface.embedded returns the i'th embedded defined (*`Named`) type of interface t for 0 <= i < t.NumEmbeddeds().
// The result is nil if the i'th embedded type is not a defined type.
// Deprecated: Use `Interface.embedded_type` which is not restricted to defined (*`Named`) types.
export function (t: &Interface).embedded(i: integer) -> &Named {
    return as_named(t.embeddeds[i])
}

// Interface.embedded_type returns the i'th embedded type of interface t for 0 <= i < t.NumEmbeddeds().
export function (t: &Interface).embedded_type(i: integer) -> Type {
    return t.embeddeds[i]
}

// Interface.num_methods returns the total number of methods of interface t.
export function (mutable t: &Interface).num_methods() -> integer {
    return t.type_set().num_methods()
}

// Interface.method returns the i'th method of interface t for 0 <= i < t.NumMethods().
// The methods are ordered by their unique Id.
export function (mutable t: &Interface).method(i: integer) -> &Func {
    return t.type_set().method(i)
}

// Interface.empty reports whether t is the empty interface.
export function (mutable t: &Interface).empty() -> boolean {
    return t.type_set().is_all()
}

// Interface.is_comparable reports whether each type in interface t's type set is comparable.
export function (mutable t: &Interface).is_comparable() -> boolean {
    return t.type_set().is_comparable(nil)
}

// Interface.is_method_set reports whether the interface t is fully described by its method
// set.
export function (mutable t: &Interface).is_method_set() -> boolean {
    return t.type_set().is_method_set()
}

// Interface.is_implicit reports whether the interface t is a wrapper for a type set literal.
export function (t: &Interface).is_implicit() -> boolean {
    return t.implicit
}

// Interface.complete computes the interface's type set. It must be called by users of
// `new_interface_type` and `new_interface` after the interface's embedded types are
// fully defined and before using the interface type in any way other than to
// form other types. The interface must not contain duplicate methods or a
// panic occurs. Complete returns the receiver.
// Interface types that have been completed are safe for concurrent use.
export function (mutable t: &Interface).complete() -> &Interface {
    if not t.complete_field {
        t.complete_field = true
    }
    t.type_set()
    return t
}

export function (t: &Interface).underlying() -> Type {
    return t
}

export function (t: &Interface).string() -> string {
    return type_string(t, nil)
}

function (mutable t: &Interface).cleanup() {
    t.type_set()
    t.check = nil
    t.embed_pos = nil
}

function (mutable check: &Checker).interface_type(mutable ityp: &Interface, mutable iface: &ast::InterfaceType, def: &TypeName) {
    let add_embedded = function(pos: token::Pos, typ: Type) {
        ityp.embeddeds = ityp.embeddeds.appending(typ)
        if ityp.embed_pos == nil {
            ityp.embed_pos = &([token::Pos])::zero()
        }
        *ityp.embed_pos = (*ityp.embed_pos).appending(pos)
    }
    for f in iface.methods.list {
        if f.names.length() == 0 {
            add_embedded(f.type.pos(), parse_union(check, f.type))
            continue
        }
        let mutable name = f.names[0]
        if name.name == "_" {
            check.error(name, BLANK_IFACE_METHOD, "methods must have a unique non-blank name")
            continue
        }
        let typ = check.typ(f.type)
        let (mutable sig, _) = try_as<&Signature>(typ)
        if sig == nil {
            if is_valid(typ) {
                check.errorf(f.type, INVALID_SYNTAX_TREE, "%s is not a method signature", typ)
            }
            continue
        }
        if sig.tparams != nil {
            let mutable at: Positioner = f.type
            {
                let (ftyp, _) = try_as<&ast::FuncType>(f.type)
                if ftyp != nil and ftyp.type_params != nil {
                    at = ftyp.type_params
                }
            }
            check.error(at, INVALID_SYNTAX_TREE, "interface methods cannot have type parameters")
        }
        let mutable recv_typ: Type = ityp
        if def != nil {
            {
                let named = as_named(def.object.typ)
                if named != nil {
                    recv_typ = named
                }
            }
        }
        sig.recv_field = new_var_inner(RECV_VAR, name.pos(), check.pkg, "", recv_typ)
        let m = new_func(name.pos(), check.pkg, name.name, sig)
        check.record_def(name, m)
        ityp.methods_field = ityp.methods_field.appending(m)
    }
    ityp.complete_field = true
    if ityp.methods_field.length() == 0 and ityp.embeddeds.length() == 0 {
        ityp.tset = &top_type_set
        return
    }
    sort_methods(ityp.methods_field)
    check.later(function() {
        compute_interface_type_set(check, iface.pos(), ityp)
    }).describef(iface, "compute type set for %s", ityp)
}
