// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/inline/escape.go
module inline

import fmt
import go.ast
import go.token
import go.types

// escape implements a simple "address-taken" escape analysis. It
// calls f for each local variable that appears on the left side of an
// assignment (escapes=false) or has its address taken (escapes=true).
// The initialization of a variable by its declaration does not count
// as an assignment.
function escape(mutable info: &types::Info, root: ast::Node, f: (&types::Var, boolean) -> unit) {
    let mutable lvalue: (ast::Expr, boolean) -> unit = nil
    lvalue = function(e: ast::Expr, escapes: boolean) {
        {
            let e = e
            when e is {
                &ast::Ident as e => {
                    {
                        let (v, ok) = try_as<&types::Var>(info.uses[e])
                        if ok {
                            if not is_pkg_level(v) {
                                f(v, escapes)
                            }
                        }
                    }
                }
                &ast::ParenExpr as e => {
                    lvalue(e.x, escapes)
                }
                &ast::IndexExpr as e => {
                    {
                        let (_, ok) = try_as<&types::Array>(info.type_of(e.x).underlying())
                        if ok {
                            lvalue(e.x, escapes)
                        }
                    }
                }
                &ast::SelectorExpr as e => {
                    {
                        let (_, ok) = try_as<&types::Struct>(info.type_of(e.x).underlying())
                        if ok {
                            lvalue(e.x, escapes)
                        }
                    }
                }
                &ast::StarExpr => {
                }
                &ast::CompositeLit => {
                }
                _ => {
                    panic(fmt::sprintf("&x on %T", e))
                }
            }
        }
    }
    ast::inspect(root, function(n: ast::Node) -> boolean {
        when n is {
            &ast::UnaryExpr as n => {
                if n.op == token::AND {
                    lvalue(n.x, true)
                }
            }
            &ast::CallExpr as n => {
                {
                    let (sel, ok) = try_as<&ast::SelectorExpr>(n.fun)
                    if ok {
                        {
                            let (mutable seln, ok) = info.selections[sel]
                            if ok and seln.kind() == types::METHOD_VAL and is_pointer((assert_as<&types::Signature>(seln.obj().type().underlying())).recv().type()) {
                                let (t_arg, indirect) = effective_receiver(seln)
                                if not indirect and not is_pointer(t_arg) {
                                    lvalue(sel.x, true)
                                }
                            }
                        }
                    }
                }
            }
            &ast::AssignStmt as n => {
                for lhs in n.lhs {
                    {
                        let (id, ok) = try_as<&ast::Ident>(lhs)
                        if ok and info.defs[id] != nil and n.tok == token::DEFINE {
                        } else {
                            lvalue(lhs, false)
                        }
                    }
                }
            }
            &ast::IncDecStmt as n => {
                lvalue(n.x, false)
            }
        }
        return true
    })
}
