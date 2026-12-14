// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains various functionality that is
// different between go/types and types2. Factoring
// out this code allows more of the rest of the code
// to be shared.

// Translated from go1.27.5 src/go/types/util.go
module types

import go.ast
import go.constant
import go.token

const IS_TYPES2 = false

// cmp_pos compares the positions p and q and returns a result r as follows:
// r <  0: p is before q
// r == 0: p and q are the same position (but may not be identical)
// r >  0: p is after q
// If p and q are in different files, p is before q if the filename
// of p sorts lexicographically before the filename of q.
function cmp_pos(p: token::Pos, q: token::Pos) -> integer {
    return (p - q) as integer
}

// has_dots reports whether the last argument in the call is followed by ...
function has_dots(call: &ast::CallExpr) -> boolean {
    return call.ellipsis.is_valid()
}

// ddd_err_pos returns the positioner for reporting an invalid ... use in a call.
function ddd_err_pos(call: &ast::CallExpr) -> Positioner {
    return call.ellipsis as AtPos
}

// isddd_array reports whether atyp is of the form [...]E.
function isddd_array(atyp: &ast::ArrayType) -> boolean {
    if atyp.len != nil {
        {
            let (ddd, _) = try_as<&ast::Ellipsis>(atyp.len)
            if ddd != nil and ddd.elt == nil {
                return true
            }
        }
    }
    return false
}

// arg_err_pos returns positioner for reporting an invalid argument count.
function arg_err_pos(call: &ast::CallExpr) -> Positioner {
    return in_node(call, call.rparen)
}

// start_pos returns the start position of node n.
function start_pos(n: ast::Node) -> token::Pos {
    return n.pos()
}

// end_pos returns the position of the first character immediately after node n.
function end_pos(n: ast::Node) -> token::Pos {
    return n.end()
}

// make_from_literal returns the constant value for the given literal string and kind.
function make_from_literal(lit: string, kind: token::Token) -> constant::Value {
    return constant::make_from_literal(lit, kind, 0)
}
