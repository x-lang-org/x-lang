// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/typeterm.go
module types2

// A term describes elementary type sets:
// ∅:  (*term)(nil)     == ∅                      // set of no types (empty set)
// 𝓤:  &term{}          == 𝓤                      // set of all types (𝓤niverse)
// T:  &term{false, T}  == {T}                    // set of type T
// ~t:  &term{true, t}   == {t' | under(t') == t}  // set of types with underlying type t
struct Term_inner {
    tilde_field: boolean,
    typ: Type,
}

export function (x: &Term_inner).string() -> string {
    when {
        x == nil => {
            return "∅"
        }
        x.typ == nil => {
            return "𝓤"
        }
        x.tilde_field => {
            return "~" + x.typ.string()
        }
        _ => {
            return x.typ.string()
        }
    }
}

// Term.equal reports whether x and y represent the same type set.
function (x: &Term_inner).equal(y: &Term_inner) -> boolean {
    when {
        x == nil or y == nil => {
            return x == y
        }
        x.typ == nil or y.typ == nil => {
            return x.typ == y.typ
        }
    }
    return x.tilde_field == y.tilde_field and identical(x.typ, y.typ)
}

// Term.union returns the union x ∪ y: zero, one, or two non-nil terms.
function (mutable x: &Term_inner).union(y: &Term_inner) -> (&Term_inner, &Term_inner) {
    when {
        x == nil and y == nil => {
            return (nil, nil)
        }
        x == nil => {
            return (y, nil)
        }
        y == nil => {
            return (x, nil)
        }
        x.typ == nil => {
            return (x, nil)
        }
        y.typ == nil => {
            return (y, nil)
        }
    }
    if x.disjoint(y) {
        return (x, y)
    }
    if x.tilde_field or not y.tilde_field {
        return (x, nil)
    }
    return (y, nil)
}

// Term.intersect returns the intersection x ∩ y.
function (mutable x: &Term_inner).intersect(y: &Term_inner) -> &Term_inner {
    when {
        x == nil or y == nil => {
            return nil
        }
        x.typ == nil => {
            return y
        }
        y.typ == nil => {
            return x
        }
    }
    if x.disjoint(y) {
        return nil
    }
    if not x.tilde_field or y.tilde_field {
        return x
    }
    return y
}

// Term.includes reports whether t ∈ x.
function (x: &Term_inner).includes(t: Type) -> boolean {
    when {
        x == nil => {
            return false
        }
        x.typ == nil => {
            return true
        }
    }
    let mutable u = t
    if x.tilde_field {
        u = u.underlying()
    }
    return identical(x.typ, u)
}

// Term.subset_of reports whether x ⊆ y.
function (mutable x: &Term_inner).subset_of(y: &Term_inner) -> boolean {
    when {
        x == nil => {
            return true
        }
        y == nil => {
            return false
        }
        y.typ == nil => {
            return true
        }
        x.typ == nil => {
            return false
        }
    }
    if x.disjoint(y) {
        return false
    }
    return not x.tilde_field or y.tilde_field
}

// Term.disjoint reports whether x ∩ y == ∅.
// x.typ and y.typ must not be nil.
function (x: &Term_inner).disjoint(y: &Term_inner) -> boolean {
    if DEBUG and (x.typ == nil or y.typ == nil) {
        panic("invalid argument(s)")
    }
    let mutable ux = x.typ
    if y.tilde_field {
        ux = ux.underlying()
    }
    let mutable uy = y.typ
    if x.tilde_field {
        uy = uy.underlying()
    }
    return not identical(ux, uy)
}
