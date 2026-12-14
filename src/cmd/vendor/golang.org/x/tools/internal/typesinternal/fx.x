// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/typesinternal/fx.go
module typesinternal

import go.ast
import go.token
import go.types

// no_effects reports whether the expression has no side effects, i.e., it
// does not modify the memory state. This function is conservative: it may
// return false even when the expression has no effect.
export function no_effects(info: &types::Info, expr: ast::Expr) -> boolean {
    let mutable no_effects = true
    ast::inspect(expr, function(n: ast::Node) -> boolean {
        when n is {
            nil | &ast::Ident | &ast::BasicLit | &ast::BinaryExpr | &ast::ParenExpr | &ast::SelectorExpr | &ast::IndexExpr | &ast::SliceExpr | &ast::TypeAssertExpr | &ast::StarExpr | &ast::CompositeLit | &ast::KeyValueExpr | &ast::FieldList | &ast::Field | &ast::Ellipsis | &ast::IndexListExpr => {
            }
            &ast::ArrayType | &ast::StructType | &ast::ChanType | &ast::FuncType | &ast::MapType | &ast::InterfaceType => {
                return false
            }
            &ast::UnaryExpr as v => {
                if v.op == token::ARROW {
                    no_effects = false
                }
            }
            &ast::CallExpr as v => {
                if not info.types[v.fun].is_type() {
                    if calls_pure_builtin(info, v) {
                    } else {
                        no_effects = false
                    }
                }
            }
            &ast::FuncLit => {
                return false
            }
            _ => {
                no_effects = false
            }
        }
        return no_effects
    })
    return no_effects
}

// calls_pure_builtin reports whether call is a call of a built-in
// function that is a pure computation over its operands (analogous to
// a + operator). Because it does not depend on program state, it may
// be evaluated at any point--though not necessarily at multiple
// points (consider new, make).
export function calls_pure_builtin(mutable info: &types::Info, call: &ast::CallExpr) -> boolean {
    {
        let (id, ok) = try_as<&ast::Ident>(ast::unparen(call.fun))
        if ok {
            {
                let (mutable b, ok) = try_as<&types::Builtin>(info.object_of(id))
                if ok {
                    when b.object.name() is {
                        "len" | "cap" | "complex" | "imag" | "real" | "make" | "new" | "max" | "min" => {
                            return true
                        }
                    }
                }
            }
        }
    }
    return false
}
