// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typeparams/normalize.go
module typeparams

import errors
import fmt
import go.types
import os
import strings

const DEBUG = false

export let err_empty_type_set = errors::new("empty type set")

// structural_terms returns a slice of terms representing the normalized
// structural type restrictions of a type parameter, if any.
// Structural type restrictions of a type parameter are created via
// non-interface types embedded in its constraint interface (directly, or via a
// chain of interface embeddings). For example, in the declaration
// type T[P interface{~int; m()}] int
// the structural restriction of the type parameter P is ~int.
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
// StructuralTerms computes these expansions and reductions, producing a
// "normalized" form of the embeddings. A structural restriction is normalized
// if it is a single union containing no interface terms, and is minimal in the
// sense that removing any term changes the set of types satisfying the
// constraint. It is left as a proof for the reader that, modulo sorting, there
// is exactly one such normalized form.
// Because the minimal representation always takes this form, StructuralTerms
// returns a slice of tilde terms corresponding to the terms of the union in
// the normalized structural restriction. An error is returned if the
// constraint interface is invalid, exceeds complexity bounds, or has an empty
// type set. In the latter case, StructuralTerms returns ErrEmptyTypeSet.
// StructuralTerms makes no guarantees about the order of terms, except that it
// is deterministic.
export function structural_terms(mutable tparam: &types::TypeParam) -> ([&types::Term], Error) {
    let constraint = tparam.constraint()
    if constraint == nil {
        return (nil, fmt::errorf("%s has nil constraint", tparam))
    }
    let (iface, _) = try_as<&types::Interface>(constraint.underlying())
    if iface == nil {
        return (nil, fmt::errorf("constraint is %T, not *types.Interface", constraint.underlying()))
    }
    return interface_term_set(iface)
}

// interface_term_set computes the normalized terms for a constraint interface,
// returning an error if the term set cannot be computed or is empty. In the
// latter case, the error will be ErrEmptyTypeSet.
// See the documentation of StructuralTerms for more information on
// normalization.
export function interface_term_set(iface: &types::Interface) -> ([&types::Term], Error) {
    return compute_term_set(iface)
}

// union_term_set computes the normalized terms for a union, returning an error
// if the term set cannot be computed or is empty. In the latter case, the
// error will be ErrEmptyTypeSet.
// See the documentation of StructuralTerms for more information on
// normalization.
export function union_term_set(union: &types::Union) -> ([&types::Term], Error) {
    return compute_term_set(union)
}

function compute_term_set(typ: types::Type) -> ([&types::Term], Error) {
    let (tset, err) = compute_term_set_internal(typ, ({types::Type: &TermSet})::new(), 0)
    if err != nil {
        return (nil, err)
    }
    if tset.terms.is_empty() {
        return (nil, err_empty_type_set)
    }
    if tset.terms.is_all() {
        return (nil, nil)
    }
    let mutable terms: [&types::Term] = nil
    for term in tset.terms {
        terms = terms.appending(types::new_term(term.tilde, term.typ))
    }
    return (terms, nil)
}

// A termSet holds the normalized set of terms for a given type.
// The name termSet is intentionally distinct from 'type set': a type set is
// all types that implement a type (and includes method restrictions), whereas
// a term set just represents the structural restrictions on a type.
struct TermSet {
    complete: boolean,
    terms: Termlist,
}

function indentf(depth: integer, format: string, args: [any]...) {
    fmt::fprintf(os::stderr, strings::repeat(".", depth) + format + "\n", args...)
}

function compute_term_set_internal(t: types::Type, mutable seen: {types::Type: &TermSet}, depth: integer) -> (&TermSet, Error) {
    let res: &TermSet = nil
    let err: Error = nil
    if t == nil {
        panic("nil type")
    }
    if DEBUG {
        indentf(depth, "%s", t.string())
        defer function() {
            if err != nil {
                indentf(depth, "=> %s", err)
            } else {
                indentf(depth, "=> %s", res.terms.string())
            }
        }()
    }
    const MAX_TERM_COUNT = 100
    {
        let (tset, ok) = seen[t]
        if ok {
            if not tset.complete {
                return (nil, fmt::errorf("cycle detected in the declaration of %s", t))
            }
            return (tset, nil)
        }
    }
    let mutable tset = &TermSet {}
    defer function() {
        tset.complete = true
    }()
    seen[t] = tset
    {
        let u = t.underlying()
        when u is {
            &types::Interface as u => {
                tset.terms = all_termlist
                for embedded in u.embedded_types() {
                    {
                        let (_, ok) = try_as<&types::TypeParam>(embedded.underlying())
                        if ok {
                            return (nil, fmt::errorf("invalid embedded type %T", embedded))
                        }
                    }
                    let (tset2, err) = compute_term_set_internal(embedded, seen, depth + 1)
                    if err != nil {
                        return (nil, err)
                    }
                    tset.terms = tset.terms.intersect(tset2.terms)
                }
            }
            &types::Union as u => {
                tset.terms = nil
                for t in u.terms() {
                    let mutable terms: Termlist = nil
                    when t.type().underlying() is {
                        &types::Interface => {
                            let (tset2, err) = compute_term_set_internal(t.type(), seen, depth + 1)
                            if err != nil {
                                return (nil, err)
                            }
                            terms = tset2.terms
                        }
                        &types::TypeParam | &types::Union => {
                            return (nil, fmt::errorf("invalid union term %T", t))
                        }
                        _ => {
                            if t.type() == types::typ[types::INVALID] {
                                continue
                            }
                            terms = [&Term { tilde: t.tilde(), typ: t.type() }]
                        }
                    }
                    tset.terms = tset.terms.union(terms)
                    if tset.terms.length() > MAX_TERM_COUNT {
                        return (nil, fmt::errorf("exceeded max term count %d", MAX_TERM_COUNT))
                    }
                }
            }
            &types::TypeParam => {
                panic("unreachable")
            }
            _ => {
                if u != types::typ[types::INVALID] {
                    tset.terms = [&Term { tilde: false, typ: t }]
                }
            }
        }
    }
    return (tset, nil)
}

// under is a facade for the go/types internal function of the same name. It is
// used by typeterm.go.
function under(t: types::Type) -> types::Type {
    return t.underlying()
}
