// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typeparams/coretype.go
module typeparams

import fmt
import go.types

// core_type returns the core type of T or nil if T does not have a core type.
// As of Go1.25, the notion of a core type has been removed from the language spec.
// See https://go.dev/blog/coretypes for more details.
// TODO(mkalil): We should eventually consider removing all uses of CoreType.
export function core_type(t: types::Type) -> types::Type {
    let mutable u = t.underlying()
    {
        let (_, ok) = try_as<&types::Interface>(u)
        if not ok {
            return u
        }
    }
    let (mutable terms, err) = normal_terms(u)
    if terms.length() == 0 or err != nil {
        return nil
    }
    u = terms[0].type().underlying()
    let mutable identical: integer = 0
    {
        identical = 1
        while identical < terms.length() {
            if not types::identical(u, terms[identical].type().underlying()) {
                break
            }
            identical += 1
        }
    }
    if identical == terms.length() {
        return u
    }
    let (mutable ch, ok) = try_as<&types::Chan>(u)
    if not ok {
        return nil
    }
    {
        let mutable chans = identical
        while chans < terms.length() {
            let (mutable curr, ok) = try_as<&types::Chan>(terms[chans].type().underlying())
            if not ok {
                return nil
            }
            if not types::identical(ch.elem(), curr.elem()) {
                return nil
            }
            if ch.dir() == types::SEND_RECV {
                ch = curr
            } else if curr.dir() != types::SEND_RECV and ch.dir() != curr.dir() {
                return nil
            }
            chans += 1
        }
    }
    return ch
}

// normal_terms returns a slice of terms representing the normalized structural
// type restrictions of a type, if any.
// For all types other than *types.TypeParam, *types.Interface, and
// *types.Union, this is just a single term with Tilde() == false and
// Type() == typ. For *types.TypeParam, *types.Interface, and *types.Union, see
// below.
// Structural type restrictions of a type parameter are created via
// non-interface types embedded in its constraint interface (directly, or via a
// chain of interface embeddings). For example, in the declaration type
// T[P interface{~int; m()}] int the structural restriction of the type
// parameter P is ~int.
// With interface embedding and unions, the specification of structural type
// restrictions may be arbitrarily complex. For example, consider the
// following:
// type A interface{ ~string|~[byte] }
// type B interface{ int|string }
// type C interface { ~string|~int }
// type T[P interface{ A|B; C }] int
// In this example, the structural type restriction of P is ~string|int: A|B
// expands to ~string|~[byte]|int|string, which reduces to ~string|~[byte]|int,
// which when intersected with C (~string|~int) yields ~string|int.
// NormalTerms computes these expansions and reductions, producing a
// "normalized" form of the embeddings. A structural restriction is normalized
// if it is a single union containing no interface terms, and is minimal in the
// sense that removing any term changes the set of types satisfying the
// constraint. It is left as a proof for the reader that, modulo sorting, there
// is exactly one such normalized form.
// Because the minimal representation always takes this form, NormalTerms
// returns a slice of tilde terms corresponding to the terms of the union in
// the normalized structural restriction. An error is returned if the type is
// invalid, exceeds complexity bounds, or has an empty type set. In the latter
// case, NormalTerms returns ErrEmptyTypeSet.
// NormalTerms makes no guarantees about the order of terms, except that it
// is deterministic.
export function normal_terms(t: types::Type) -> ([&types::Term], Error) {
    let mutable typ = types::unalias(t)
    {
        let (mutable named, ok) = try_as<&types::Named>(typ)
        if ok {
            typ = named.underlying()
        }
    }
    when typ is {
        &types::TypeParam as typ => {
            return structural_terms(typ)
        }
        &types::Union as typ => {
            return union_term_set(typ)
        }
        &types::Interface as typ => {
            return interface_term_set(typ)
        }
        _ => {
            return ([types::new_term(false, t)], nil)
        }
    }
}

// deref returns the type of the variable pointed to by t,
// if t's core type is a pointer; otherwise it returns t.
// Do not assume that Deref(T)==T implies T is not a pointer:
// consider "type T *T", for example.
// TODO(adonovan): ideally this would live in typesinternal, but that
// creates an import cycle. Move there when we melt this package down.
export function deref(t: types::Type) -> types::Type {
    {
        let (mutable ptr, ok) = try_as<&types::Pointer>(core_type(t))
        if ok {
            return ptr.elem()
        }
    }
    return t
}

// must_deref returns the type of the variable pointed to by t.
// It panics if t's core type is not a pointer.
// TODO(adonovan): ideally this would live in typesinternal, but that
// creates an import cycle. Move there when we melt this package down.
export function must_deref(t: types::Type) -> types::Type {
    {
        let (mutable ptr, ok) = try_as<&types::Pointer>(core_type(t))
        if ok {
            return ptr.elem()
        }
    }
    panic(fmt::sprintf("%v is not a pointer", t))
}
