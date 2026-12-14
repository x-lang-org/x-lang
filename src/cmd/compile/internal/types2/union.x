// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/union.go
module types2

import cmd.compile.internal.syntax
import internal.types.errors as .

// A Union represents a union of terms embedded in an interface.
export struct Union {
    terms: [&Term],
}

// new_union returns a new Union type with the given terms.
// It is an error to create an empty union; they are syntactically not possible.
export function new_union(terms: [&Term]) -> &Union {
    if terms.length() == 0 {
        panic("empty union")
    }
    return &Union { terms: terms }
}

export function (u: &Union).len() -> integer {
    return u.terms.length()
}

export function (u: &Union).term(i: integer) -> &Term {
    return u.terms[i]
}

export function (u: &Union).underlying() -> Type {
    return u
}

export function (u: &Union).string() -> string {
    return type_string(u, nil)
}

// A Term represents a term in a Union.
export type Term = Term_inner

// new_term returns a new union term.
export function new_term(tilde: boolean, typ: Type) -> &Term {
    return &Term { tilde_field: tilde, typ: typ }
}

export function (t: &Term).tilde() -> boolean {
    return t.tilde_field
}

export function (t: &Term).type() -> Type {
    return t.typ
}

export function (t: &Term).string() -> string {
    return (t as &Term_inner).string()
}

// Avoid excessive type-checking times due to quadratic termlist operations.
const MAX_TERM_COUNT = 100

// parse_union parses uexpr as a union of expressions.
// The result is a Union type, or Typ`INVALID` for some errors.
function parse_union(mutable check: &Checker, uexpr: syntax::Expr) -> Type {
    let (blist, tlist) = flatten_union(nil, uexpr)
    assert(blist.length() == tlist.length() - 1)
    let mutable terms: [&Term] = nil
    let mutable u: Type = nil
    for (i, x) in tlist {
        let term = parse_tilde(check, x)
        if tlist.length() == 1 and not term.tilde_field {
            return term.typ
        }
        if terms.length() >= MAX_TERM_COUNT {
            if is_valid(u) {
                check.errorf(x, INVALID_UNION, "cannot handle more than %d union terms (implementation limitation)", MAX_TERM_COUNT)
                u = typ[INVALID]
            }
        } else {
            terms = terms.appending(term)
            u = &Union { terms: terms }
        }
        if i > 0 {
            check.record_type_and_value(blist[i - 1], TYPEXPR, u, nil)
        }
    }
    if not is_valid(u) {
        return u
    }
    check.later(function() {
        for (i, t) in terms {
            if not is_valid(t.typ) {
                continue
            }
            let u = t.typ.underlying()
            let (mutable f, _) = try_as<&Interface>(u)
            if t.tilde_field {
                if f != nil {
                    check.errorf(tlist[i], INVALID_UNION, "invalid use of ~ (%s is an interface)", t.typ)
                    continue
                }
                if not identical(u, t.typ) {
                    check.errorf(tlist[i], INVALID_UNION, "invalid use of ~ (underlying type of %s is %s)", t.typ, u)
                    continue
                }
            }
            if f != nil {
                let mutable tset = f.type_set()
                when {
                    tset.num_methods() != 0 => {
                        check.errorf(tlist[i], INVALID_UNION, "cannot use %s in union (%s contains methods)", t, t)
                    }
                    t.typ == universe_comparable.type() => {
                        check.error(tlist[i], INVALID_UNION, "cannot use comparable in union")
                    }
                    tset.comparable => {
                        check.errorf(tlist[i], INVALID_UNION, "cannot use %s in union (%s embeds comparable)", t, t)
                    }
                }
                continue
            }
            {
                let j = overlapping_term(terms[..<i], t)
                if j >= 0 {
                    check.soft_errorf(tlist[i], INVALID_UNION, "overlapping terms %s and %s", t, terms[j])
                }
            }
        }
    }).describef(uexpr, "check term validity %s", uexpr)
    return u
}

function parse_tilde(mutable check: &Checker, tx: syntax::Expr) -> &Term {
    let mutable x = tx
    let mutable tilde: boolean = false
    {
        let (op, _) = try_as<&syntax::Operation>(x)
        if op != nil and op.op == syntax::TILDE {
            x = op.x
            tilde = true
        }
    }
    let mutable typ_1 = check.typ(x)
    if is_type_param(typ_1) {
        if tilde {
            check.errorf(x, MISPLACED_TYPE_PARAM, "type in term %s cannot be a type parameter", tx)
        } else {
            check.error(x, MISPLACED_TYPE_PARAM, "term cannot be a type parameter")
        }
        typ_1 = typ[INVALID]
    }
    let term = new_term(tilde, typ_1)
    if tilde {
        check.record_type_and_value(tx, TYPEXPR, &Union { terms: [term] }, nil)
    }
    return term
}

// overlapping_term reports the index of the term x in terms which is
// overlapping (not disjoint) from y. The result is < 0 if there is no
// such term. The type of term y must not be an interface, and terms
// with an interface type are ignored in the terms list.
function overlapping_term(terms: [&Term], y: &Term) -> integer {
    assert(not is_interface(y.typ))
    for (i, x) in terms {
        if is_interface(x.typ) {
            continue
        }
        if DEBUG {
            if x == nil or x.typ == nil or y == nil or y.typ == nil {
                panic("empty or top union term")
            }
        }
        if not (x as &Term_inner).disjoint(y as &Term_inner) {
            return i
        }
    }
    return -1
}

// flatten_union walks a union type expression of the form A | B | C | ...,
// extracting both the binary exprs (blist) and leaf types (tlist).
function flatten_union(list: [syntax::Expr], mutable x: syntax::Expr) -> ([syntax::Expr], [syntax::Expr]) {
    let mutable blist: [syntax::Expr] = nil
    let mutable tlist: [syntax::Expr] = nil
    {
        let (o, _) = try_as<&syntax::Operation>(x)
        if o != nil and o.op == syntax::OR {
            (blist, tlist) = flatten_union(list, o.x)
            blist = blist.appending(o)
            x = o.y
        }
    }
    return (blist, tlist.appending(x))
}
