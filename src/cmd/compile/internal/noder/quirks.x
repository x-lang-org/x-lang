// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/quirks.go
module noder

import fmt
import cmd.compile.internal.syntax

// type_expr_end_pos returns the position that noder would leave base.Pos
// after parsing the given type expression.
// Deprecated: This function exists to emulate position semantics from
// Go 1.17, necessary for compatibility with the backend DWARF
// generation logic that assigns variables to their appropriate scope.
function type_expr_end_pos(mutable expr0: syntax::Expr) -> syntax::Pos {
    loop {
        {
            let expr = expr0
            when expr is {
                &syntax::Name as expr => {
                    return expr.pos()
                }
                &syntax::SelectorExpr as expr => {
                    return expr.x.pos()
                }
                &syntax::ParenExpr as expr => {
                    expr0 = expr.x
                }
                &syntax::Operation as expr => {
                    assert(expr.op == syntax::MUL)
                    assert(expr.y == nil)
                    expr0 = expr.x
                }
                &syntax::ArrayType as expr => {
                    expr0 = expr.elem
                }
                &syntax::ChanType as expr => {
                    expr0 = expr.elem
                }
                &syntax::DotsType as expr => {
                    expr0 = expr.elem
                }
                &syntax::MapType as expr => {
                    expr0 = expr.value
                }
                &syntax::SliceType as expr => {
                    expr0 = expr.elem
                }
                &syntax::StructType as expr => {
                    return expr.pos()
                }
                &syntax::InterfaceType as expr => {
                    expr0 = last_field_type(expr.method_list)
                    if expr0 == nil {
                        return expr.pos()
                    }
                }
                &syntax::FuncType as expr => {
                    expr0 = last_field_type(expr.result_list)
                    if expr0 == nil {
                        expr0 = last_field_type(expr.param_list)
                        if expr0 == nil {
                            return expr.pos()
                        }
                    }
                }
                &syntax::IndexExpr as expr => {
                    let targs = syntax::unpack_list_expr(expr.index)
                    expr0 = targs[targs.length() - 1]
                }
                _ => {
                    panic(fmt::sprintf("%s: unexpected type expression %v", expr.pos(), syntax::string_val(expr)))
                }
            }
        }
    }
}

function last_field_type(fields: [&syntax::Field]) -> syntax::Expr {
    if fields.length() == 0 {
        return nil
    }
    return fields[fields.length() - 1].type
}
