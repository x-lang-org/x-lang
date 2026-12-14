// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package typeparams contains common utilities for writing tools that
// interact with generic Go code, as introduced with Go 1.18. It
// supplements the standard library APIs. Notably, the StructuralTerms
// API computes a minimal representation of the structural
// restrictions on a type parameter.
//
// An external version of these APIs is available in the
// golang.org/x/exp/typeparams module.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typeparams/common.go
module typeparams

import go.ast
import go.token
import go.types

// unpack_index_expr extracts data from AST nodes that represent index
// expressions.
// For an ast.IndexExpr, the resulting indices slice will contain exactly one
// index expression. For an ast.IndexListExpr (go1.18+), it may have a variable
// number of index expressions.
// For nodes that don't represent index expressions, the first return value of
// UnpackIndexExpr will be nil.
export function unpack_index_expr(n: ast::Node) -> (ast::Expr, token::Pos, [ast::Expr], token::Pos) {
    when n is {
        &ast::IndexExpr as e => {
            return (e.x, e.lbrack, [e.index], e.rbrack)
        }
        &ast::IndexListExpr as e => {
            return (e.x, e.lbrack, e.indices, e.rbrack)
        }
    }
    return (nil, token::NO_POS, nil, token::NO_POS)
}

// pack_index_expr returns an *ast.IndexExpr or *ast.IndexListExpr, depending on
// the cardinality of indices. Calling PackIndexExpr with indices.length() == 0
// will panic.
export function pack_index_expr(x: ast::Expr, lbrack: token::Pos, indices: [ast::Expr], rbrack: token::Pos) -> ast::Expr {
    when indices.length() is {
        0 => {
            panic("empty indices")
        }
        1 => {
            return &ast::IndexExpr { x: x, lbrack: lbrack, index: indices[0], rbrack: rbrack }
        }
        _ => {
            return &ast::IndexListExpr { x: x, lbrack: lbrack, indices: indices, rbrack: rbrack }
        }
    }
}

// is_type_param reports whether t is a type parameter (or an alias of one).
export function is_type_param(t: types::Type) -> boolean {
    let (_, ok) = try_as<&types::TypeParam>(types::unalias(t))
    return ok
}
