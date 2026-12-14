// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains various functionality that is
// different between go/types and types2. Factoring
// out this code allows more of the rest of the code
// to be shared.

// Translated from go1.27.5 src/cmd/compile/internal/types2/util.go
module types2

import cmd.compile.internal.syntax
import go.constant
import go.token

const IS_TYPES2 = true

// cmp_pos compares the positions p and q and returns a result r as follows:
// r <  0: p is before q
// r == 0: p and q are the same position (but may not be identical)
// r >  0: p is after q
// If p and q are in different files, p is before q if the filename
// of p sorts lexicographically before the filename of q.
function cmp_pos(p: syntax::Pos, q: syntax::Pos) -> integer {
    return p.cmp(q)
}

// has_dots reports whether the last argument in the call is followed by ...
function has_dots(call: &syntax::CallExpr) -> boolean {
    return call.has_dots
}

// ddd_err_pos returns the node (poser) for reporting an invalid ... use in a call.
function ddd_err_pos(call: &syntax::CallExpr) -> &syntax::CallExpr {
    return call
}

// isddd_array reports whether atyp is of the form [...]E.
function isddd_array(atyp: &syntax::ArrayType) -> boolean {
    return atyp.len == nil
}

// arg_err_pos returns the node (poser) for reporting an invalid argument count.
function arg_err_pos(call: &syntax::CallExpr) -> &syntax::CallExpr {
    return call
}

// expr_string returns a string representation of x.
export function expr_string(x: syntax::Node) -> string {
    return syntax::string_val(x)
}

// start_pos returns the start position of node n.
function start_pos(n: syntax::Node) -> syntax::Pos {
    return syntax::start_pos(n)
}

// end_pos returns the position of the first character immediately after node n.
function end_pos(n: syntax::Node) -> syntax::Pos {
    return syntax::end_pos(n)
}

// in_node is a dummy function returning pos.
function in_node(_: syntax::Node, pos: syntax::Pos) -> syntax::Pos {
    return pos
}

// make_from_literal returns the constant value for the given literal string and kind.
function make_from_literal(lit: string, kind: syntax::LitKind) -> constant::Value {
    return constant::make_from_literal(lit, kind2tok[kind], 0)
}

let kind2tok = ([token::Token; 5]) { token::INT, token::FLOAT, token::IMAG, token::CHAR, token::STRING }
