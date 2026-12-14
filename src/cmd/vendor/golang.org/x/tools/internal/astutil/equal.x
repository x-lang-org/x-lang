// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/astutil/equal.go
module astutil

import go.ast
import go.token
import reflect

// equal reports whether two nodes are structurally equal,
// ignoring fields of type `token::Pos`, `ast::Object`,
// and `ast::Scope`, and comments.
// The operands x and y may be nil.
// A nil slice is not equal to an empty slice.
// The provided function determines whether two identifiers
// should be considered identical.
export function equal(x: ast::Node, y: ast::Node, identical: (&ast::Ident, &ast::Ident) -> boolean) -> boolean {
    if x == nil or y == nil {
        return x == y
    }
    return equal_inner(reflect::value_of(x), reflect::value_of(y), identical)
}

// equal_syntax reports whether x and y are equal.
// Identifiers are considered equal if they are spelled the same.
// Comments are ignored.
export function equal_syntax(x: ast::Expr, y: ast::Expr) -> boolean {
    let same_name = function(x: &ast::Ident, y: &ast::Ident) -> boolean {
        return x.name == y.name
    }
    return equal(x, y, same_name)
}

function equal_inner(x: reflect::Value, y: reflect::Value, identical: (&ast::Ident, &ast::Ident) -> boolean) -> boolean {
    if x.type() != y.type() {
        return false
    }
    when x.kind() is {
        reflect::POINTER => {
            if x.is_nil() or y.is_nil() {
                return x.is_nil() == y.is_nil()
            }
            when x.interface() is {
                &ast::Object | &ast::Scope | &ast::CommentGroup => {
                    return true
                }
                &ast::Ident as t => {
                    return identical(t, assert_as<&ast::Ident>(y.interface()))
                }
                _ => {
                    return equal_inner(x.elem(), y.elem(), identical)
                }
            }
        }
        reflect::INTERFACE => {
            if x.is_nil() or y.is_nil() {
                return x.is_nil() == y.is_nil()
            }
            return equal_inner(x.elem(), y.elem(), identical)
        }
        reflect::STRUCT => {
            for i in 0..<x.num_field() {
                let xf = x.field(i)
                let yf = y.field(i)
                {
                    let (xpos, ok) = try_as<token::Pos>(xf.interface())
                    if ok {
                        let ypos = assert_as<token::Pos>(yf.interface())
                        if xpos.is_valid() != ypos.is_valid() {
                            return false
                        }
                    } else if not equal_inner(xf, yf, identical) {
                        return false
                    }
                }
            }
            return true
        }
        reflect::SLICE => {
            if x.is_nil() or y.is_nil() {
                return x.is_nil() == y.is_nil()
            }
            if x.len() != y.len() {
                return false
            }
            for i in 0..<x.len() {
                if not equal_inner(x.index(i), y.index(i), identical) {
                    return false
                }
            }
            return true
        }
        reflect::STRING => {
            return x.string() == y.string()
        }
        reflect::BOOL => {
            return x.bool() == y.bool()
        }
        reflect::INT => {
            return x.int() == y.int()
        }
        _ => {
            panic(x)
        }
    }
}
