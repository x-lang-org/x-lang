// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements typechecking of index/slice expressions.

// X 0.0.1 — src/go/types/index.x
module types

import go.ast
import go.constant
import go.token
import internal.types.errors as .

// If e is a valid function instantiation, indexExpr returns true.
// In that case x represents the uninstantiated function value and
// it is the caller's responsibility to instantiate the function.
function (mutable check: &Checker).index_expr(mutable x: &Operand, e: &IndexedExpr) -> boolean {
    check.expr_or_type(x, e.x, true)
    when x.mode() is {
        INVALID_inner => {
            check.use(e.indices...)
            return false
        }
        TYPEXPR => {
            x.invalidate()
            x.typ_ = check.var_type(e.orig)
            if is_valid(x.typ()) {
                x.mode_ = TYPEXPR
            }
            return false
        }
        VALUE => {
            {
                let (mutable sig, _) = try_as<&Signature>(x.typ().underlying())
                if sig != nil and sig.type_params().len() > 0 {
                    return true
                }
            }
        }
    }
    check.non_generic(nil, x)
    if not x.is_valid() {
        return false
    }
    if not check.is_complete(x.typ()) {
        x.invalidate()
        return false
    }
    when x.typ().underlying() is {
        &Pointer as typ_1 => {
            if not check.is_complete(typ_1.base) {
                x.invalidate()
                return false
            }
        }
        &Map as typ_1 => {
            if not check.is_complete(typ_1.elem_field) {
                x.invalidate()
                return false
            }
        }
    }
    let mutable valid = false
    let mutable length = (-1) as int64
    when x.typ().underlying() is {
        &Basic as typ_1 => {
            if is_string(typ_1) {
                valid = true
                if x.mode() == CONSTANT_ {
                    length = constant::string_len(x.val)
                }
                x.mode_ = VALUE
                x.typ_ = universe_byte
            }
        }
        &Array as typ_1 => {
            valid = true
            length = typ_1.len_field
            if x.mode() != VARIABLE {
                x.mode_ = VALUE
            }
            x.typ_ = typ_1.elem_field
        }
        &Pointer as typ_1 => {
            {
                let (typ_1, _) = try_as<&Array>(typ_1.base.underlying())
                if typ_1 != nil {
                    valid = true
                    length = typ_1.len_field
                    x.mode_ = VARIABLE
                    x.typ_ = typ_1.elem_field
                }
            }
        }
        &Slice as typ_1 => {
            valid = true
            x.mode_ = VARIABLE
            x.typ_ = typ_1.elem_field
        }
        &Map as typ_1 => {
            let index = check.single_index(e)
            if index == nil {
                x.invalidate()
                return false
            }
            let mutable key = Operand {}
            check.generic_expr(&key, index, nil)
            check.assignment(&key, typ_1.key_field, "map index")
            x.mode_ = MAPINDEX
            x.typ_ = typ_1.elem_field
            x.expr = e.orig
            return false
        }
        &Interface => {
            if not is_type_param(x.typ()) {
                break
            }
            let mutable key: Type = nil
            let mutable elem: Type = nil
            let mutable mode = VARIABLE
            if under_is(x.typ(), function(u: Type) -> boolean {
                let mutable l = (-1) as int64
                let mutable k: Type = nil
                let mutable e: Type = nil
                when u is {
                    &Basic as t => {
                        if is_string(t) {
                            e = universe_byte
                            mode = VALUE
                        }
                    }
                    &Array as t => {
                        l = t.len_field
                        e = t.elem_field
                        if x.mode() != VARIABLE {
                            mode = VALUE
                        }
                    }
                    &Pointer as t => {
                        {
                            let (t, _) = try_as<&Array>(t.base.underlying())
                            if t != nil {
                                l = t.len_field
                                e = t.elem_field
                            }
                        }
                    }
                    &Slice as t => {
                        e = t.elem_field
                    }
                    &Map as t => {
                        k = t.key_field
                        e = t.elem_field
                    }
                }
                if e == nil {
                    return false
                }
                if elem == nil {
                    length = l
                    (key, elem) = (k, e)
                    return true
                }
                if not identical(key, k) {
                    return false
                }
                if not identical(elem, e) {
                    return false
                }
                if l >= 0 and l < length {
                    length = l
                }
                return true
            }) {
                if key != nil {
                    let index = check.single_index(e)
                    if index == nil {
                        x.invalidate()
                        return false
                    }
                    let mutable k = Operand {}
                    check.generic_expr(&k, index, nil)
                    check.assignment(&k, key, "map index")
                    x.mode_ = MAPINDEX
                    x.typ_ = elem
                    x.expr = e.orig
                    return false
                }
                valid = true
                x.mode_ = mode
                x.typ_ = elem
            }
        }
    }
    if not valid {
        check.errorf(x, NON_INDEXABLE_OPERAND, "cannot index %s", x)
        check.use(e.indices...)
        x.invalidate()
        return false
    }
    let index = check.single_index(e)
    if index == nil {
        x.invalidate()
        return false
    }
    if x.typ() == nil {
        x.typ_ = typ[INVALID]
    }
    check.index(index, length)
    return false
}

function (mutable check: &Checker).slice_expr(mutable x: &Operand, e: &ast::SliceExpr) {
    check.expr(nil, x, e.x)
    if not x.is_valid() {
        check.use(e.low, e.high, e.max)
        return
    }
    let mutable ct: Type = nil
    let mutable cu: Type = nil
    let mutable has_string: boolean = false
    typeset(x.typ())(function(t: Type, mutable u: Type) -> boolean {
        if u == nil {
            check.errorf(x, NON_SLICEABLE_OPERAND, "cannot slice %s: no specific type in %s", x, x.typ())
            cu = nil
            return false
        }
        if is_string(u) {
            u = new_slice(universe_byte)
            has_string = true
        }
        if cu == nil {
            (ct, cu) = (t, u)
            return true
        }
        if not identical(cu, u) {
            check.errorf(x, NON_SLICEABLE_OPERAND, "cannot slice %s: %s and %s have different underlying types", x, ct, t)
            cu = nil
            return false
        }
        return true
    })
    if has_string {
        cu = typ[STRING]
        if not is_type_param(x.typ()) {
            cu = x.typ().underlying()
        }
    }
    {
        let (p, ok) = try_as<&Pointer>(x.typ().underlying())
        if ok and not check.is_complete(p.base) {
            x.invalidate()
            return
        }
    }
    let mutable valid = false
    let mutable length = (-1) as int64
    when cu is {
        nil => {
            x.invalidate()
            return
        }
        &Basic as u => {
            if is_string(u) {
                if e.slice3 {
                    let mutable at = e.max
                    if at == nil {
                        at = e
                    }
                    check.error(at, INVALID_SLICE_EXPR, INVALID_OP + "3-index slice of string")
                    x.invalidate()
                    return
                }
                valid = true
                if x.mode() == CONSTANT_ {
                    length = constant::string_len(x.val)
                }
                if is_untyped(x.typ()) {
                    x.typ_ = typ[STRING]
                }
            }
        }
        &Array as u => {
            valid = true
            length = u.len_field
            if x.mode() != VARIABLE {
                check.errorf(x, NON_SLICEABLE_OPERAND, "cannot slice unaddressable value %s", x)
                x.invalidate()
                return
            }
            x.typ_ = &Slice { elem_field: u.elem_field }
        }
        &Pointer as u => {
            {
                let (u, _) = try_as<&Array>(u.base.underlying())
                if u != nil {
                    valid = true
                    length = u.len_field
                    x.typ_ = &Slice { elem_field: u.elem_field }
                }
            }
        }
        &Slice => {
            valid = true
        }
    }
    if not valid {
        check.errorf(x, NON_SLICEABLE_OPERAND, "cannot slice %s", x)
        x.invalidate()
        return
    }
    x.mode_ = VALUE
    if e.slice3 and (e.high == nil or e.max == nil) {
        check.error(in_node(e, e.rbrack), INVALID_SYNTAX_TREE, "2nd and 3rd index required in 3-index slice")
        x.invalidate()
        return
    }
    let mutable ind: [int64; 3] = ([int64; 3])::zero()
    for (i, expr) in (([ast::Expr]) { e.low, e.high, e.max }) {
        let mutable x = (-1) as int64
        when {
            expr != nil => {
                let mutable max = (-1) as int64
                if length >= 0 {
                    max = length + 1
                }
                {
                    let (_, v) = check.index(expr, max)
                    if v >= 0 {
                        x = v
                    }
                }
            }
            i == 0 => {
                x = 0
            }
            length >= 0 => {
                x = length
            }
        }
        ind[i] = x
    }
    label 'l:
    for (i, x) in ind[..<ind.length() - 1] {
        if x > 0 {
            for (j, y) in ind[i + 1..] {
                if y >= 0 and y < x {
                    let at = ([ast::Expr]) { e.low, e.high, e.max }[i + 1 + j]
                    check.errorf(at, SWAPPED_SLICE_INDICES, "invalid slice indices: %d < %d", y, x)
                    break 'l
                }
            }
        }
    }
}

// Checker.single_index returns the (single) index from the index expression e.
// If the index is missing, or if there are multiple indices, an error
// is reported and the result is nil.
function (mutable check: &Checker).single_index(expr: &IndexedExpr) -> ast::Expr {
    if expr.indices.length() == 0 {
        check.errorf(expr.orig, INVALID_SYNTAX_TREE, "index expression %v with 0 indices", expr)
        return nil
    }
    if expr.indices.length() > 1 {
        check.error(expr.indices[1], INVALID_INDEX, INVALID_OP + "more than one index")
    }
    return expr.indices[0]
}

// Checker.index checks an index expression for validity.
// If max >= 0, it is the upper bound for index.
// If the result typ is != Typ`INVALID`, index is valid and typ is its (possibly named) integer type.
// If the result val >= 0, index is valid and val is its constant int value.
function (mutable check: &Checker).index(index: ast::Expr, max: int64) -> (Type, int64) {
    let mutable typ_1: Type = nil
    let mutable val: int64 = 0
    typ_1 = typ[INVALID]
    val = -1
    let mutable x = Operand {}
    check.expr(nil, &x, index)
    if not check.is_valid_index(&x, INVALID_INDEX, "index", false) {
        return (typ_1, val)
    }
    if x.mode() != CONSTANT_ {
        return (x.typ(), -1)
    }
    if x.val.kind() == constant::UNKNOWN {
        return (typ_1, val)
    }
    let (v, ok) = constant::int64_val(x.val)
    assert(ok)
    if max >= 0 and v >= max {
        check.errorf(&x, INVALID_INDEX, INVALID_ARG + "index %s out of bounds [0:%d]", x.val.string(), max)
        return (typ_1, val)
    }
    return (x.typ(), v)
}

function (mutable check: &Checker).is_valid_index(mutable x: &Operand, code: Code, what: string, allow_negative: boolean) -> boolean {
    if not x.is_valid() {
        return false
    }
    check.convert_untyped(x, typ[INT])
    if not x.is_valid() {
        return false
    }
    if not all_integer(x.typ()) {
        check.errorf(x, code, INVALID_ARG + "%s %s must be integer", what, x)
        return false
    }
    if x.mode() == CONSTANT_ {
        if not allow_negative and constant::sign(x.val) < 0 {
            check.errorf(x, code, INVALID_ARG + "%s %s must not be negative", what, x)
            return false
        }
        if not representable_const(x.val, check, typ[INT], &x.val) {
            check.errorf(x, code, INVALID_ARG + "%s %s overflows int", what, x)
            return false
        }
    }
    return true
}

// IndexedExpr wraps an ast.IndexExpr or ast.IndexListExpr.
// Orig holds the original ast.Expr from which this indexedExpr was derived.
// Note: indexedExpr (intentionally) does not wrap ast.Expr, as that leads to
// accidental misuse such as encountered in golang/go#63933.
// TODO(rfindley): remove this helper, in favor of just having a helper
// function that returns indices.
struct IndexedExpr {
    orig: ast::Expr,
    x: ast::Expr,
    lbrack: token::Pos,
    indices: [ast::Expr],
    rbrack: token::Pos,
}

export function (x: &IndexedExpr).pos() -> token::Pos {
    return x.orig.pos()
}

function unpack_indexed_expr(n: ast::Node) -> &IndexedExpr {
    when n is {
        &ast::IndexExpr as e => {
            return &IndexedExpr { orig: e, x: e.x, lbrack: e.lbrack, indices: [e.index], rbrack: e.rbrack }
        }
        &ast::IndexListExpr as e => {
            return &IndexedExpr { orig: e, x: e.x, lbrack: e.lbrack, indices: e.indices, rbrack: e.rbrack }
        }
    }
    return nil
}
