// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/refactor/inline/calleefx.go
module inline

import go.ast
import go.token
import go.types
import "golang.org/x/tools/internal/typesinternal"

const RINF = -1

const WINF = -2

// calleefx returns a list of parameter indices indicating the order
// in which parameters are first referenced during evaluation of the
// callee, relative both to each other and to other effects of the
// callee (if any), such as arbitrary reads (rinf) and arbitrary
// effects (winf), including unknown control flow. Each parameter
// that is referenced appears once in the list.
// For example, the effects list of this function:
// func f(x, y, z int) int {
// return y + x + g() + z
// }
// is [1 0 -2 2], indicating reads of y and x, followed by the unknown
// effects of the g() call, and finally the read of parameter z. This
// information is used during inlining to ascertain when it is safe
// for parameter references to be replaced by their corresponding
// argument expressions. Such substitutions are permitted only when
// they do not cause "write" operations (those with effects) to
// commute with "read" operations (those that have no effect but are
// not pure). Impure operations may be reordered with other impure
// operations, and pure operations may be reordered arbitrarily.
// The analysis ignores the effects of runtime panics, on the
// assumption that well-behaved programs shouldn't encounter them.
function calleefx(info: &types::Info, body: &ast::BlockStmt, param_infos: {&types::Var: &ParamInfo}) -> [integer] {
    let mutable effects: [integer] = nil
    let mutable seen = ({integer: boolean})::new()
    let effect = function(i: integer) {
        if not seen[i] {
            seen[i] = true
            effects = effects.appending(i)
        }
    }
    let unknown = function() {
        effect(WINF)
        for pinfo in param_infos.values() {
            if not pinfo.is_result and pinfo.refs.length() > 0 {
                effect(pinfo.index)
            }
        }
    }
    let mutable visit_expr: (ast::Expr) -> unit = nil
    let mutable visit_stmt: (ast::Stmt) -> boolean = nil
    visit_expr = function(n: ast::Expr) {
        {
            let n = n
            when n is {
                &ast::Ident as n => {
                    {
                        let (mutable v, ok) = try_as<&types::Var>(info.uses[n])
                        if ok and not v.is_field() {
                            if v.parent() == v.pkg().scope() {
                                effect(RINF)
                            }
                            {
                                let (pinfo, ok) = param_infos[v]
                                if ok and not pinfo.is_result {
                                    effect(pinfo.index)
                                }
                            }
                        }
                    }
                }
                &ast::BasicLit => {
                }
                &ast::FuncLit => {
                }
                &ast::CompositeLit as n => {
                    for elt in n.elts {
                        visit_expr(elt)
                    }
                }
                &ast::ParenExpr as n => {
                    visit_expr(n.x)
                }
                &ast::SelectorExpr as n => {
                    {
                        let (mutable seln, ok) = info.selections[n]
                        if ok {
                            visit_expr(n.x)
                            when seln.kind() is {
                                types::METHOD_EXPR => {
                                }
                                types::METHOD_VAL | types::FIELD_VAL => {
                                    if indirect_selection(seln) {
                                        effect(RINF)
                                    }
                                }
                            }
                        } else {
                            visit_expr(n.sel)
                        }
                    }
                }
                &ast::IndexExpr as n => {
                    {
                        let tv = info.types[n.index]
                        if tv.is_type() {
                        } else {
                            visit_expr(n.x)
                            visit_expr(n.index)
                            when tv.type.underlying() is {
                                &types::Slice | &types::Pointer => {
                                    effect(RINF)
                                }
                            }
                        }
                    }
                }
                &ast::IndexListExpr => {
                }
                &ast::SliceExpr as n => {
                    visit_expr(n.x)
                    visit_expr(n.low)
                    visit_expr(n.high)
                    visit_expr(n.max)
                }
                &ast::TypeAssertExpr as n => {
                    visit_expr(n.x)
                }
                &ast::CallExpr as n => {
                    if info.types[n.fun].is_type() {
                        visit_expr(n.args[0])
                    } else {
                        visit_expr(n.fun)
                        for (i, arg) in n.args {
                            if i == 0 and info.types[arg].is_type() {
                                continue
                            }
                            visit_expr(arg)
                        }
                        if not typesinternal::calls_pure_builtin(info, n) {
                            unknown()
                        }
                    }
                }
                &ast::StarExpr as n => {
                    visit_expr(n.x)
                    effect(RINF)
                }
                &ast::UnaryExpr as n => {
                    visit_expr(n.x)
                    if n.op == token::ARROW {
                        unknown()
                    }
                }
                &ast::BinaryExpr as n => {
                    visit_expr(n.x)
                    visit_expr(n.y)
                }
                &ast::KeyValueExpr as n => {
                    visit_expr(n.key)
                    visit_expr(n.value)
                }
                &ast::BadExpr => {
                }
                nil => {
                }
                _ => {
                    panic(n)
                }
            }
        }
    }
    visit_stmt = function(n: ast::Stmt) -> boolean {
        {
            let n = n
            when n is {
                &ast::DeclStmt as n => {
                    let decl = assert_as<&ast::GenDecl>(n.decl)
                    for spec in decl.specs {
                        when spec is {
                            &ast::ValueSpec as spec => {
                                for v in spec.values {
                                    visit_expr(v)
                                }
                            }
                            &ast::TypeSpec => {
                            }
                        }
                    }
                }
                &ast::LabeledStmt as n => {
                    return visit_stmt(n.stmt)
                }
                &ast::ExprStmt as n => {
                    visit_expr(n.x)
                }
                &ast::SendStmt as n => {
                    visit_expr(n.chan)
                    visit_expr(n.value)
                    unknown()
                }
                &ast::IncDecStmt as n => {
                    visit_expr(n.x)
                    unknown()
                }
                &ast::AssignStmt as n => {
                    for lhs in n.lhs {
                        visit_expr(lhs)
                    }
                    for rhs in n.rhs {
                        visit_expr(rhs)
                    }
                    for lhs in n.lhs {
                        let (id, _) = try_as<&ast::Ident>(lhs)
                        if id != nil and id.name == "_" {
                            continue
                        }
                        if n.tok == token::DEFINE and id != nil and info.defs[id] != nil {
                            continue
                        }
                        unknown()
                        break
                    }
                }
                &ast::GoStmt as n => {
                    visit_expr(n.call.fun)
                    for arg in n.call.args {
                        visit_expr(arg)
                    }
                    unknown()
                }
                &ast::DeferStmt as n => {
                    visit_expr(n.call.fun)
                    for arg in n.call.args {
                        visit_expr(arg)
                    }
                    unknown()
                }
                &ast::ReturnStmt as n => {
                    for res in n.results {
                        visit_expr(res)
                    }
                    return false
                }
                &ast::BlockStmt as n => {
                    for stmt in n.list {
                        if not visit_stmt(stmt) {
                            return false
                        }
                    }
                }
                &ast::BranchStmt => {
                    unknown()
                }
                &ast::IfStmt as n => {
                    visit_stmt(n.init)
                    visit_expr(n.cond)
                    unknown()
                }
                &ast::SwitchStmt as n => {
                    visit_stmt(n.init)
                    visit_expr(n.tag)
                    unknown()
                }
                &ast::TypeSwitchStmt as n => {
                    visit_stmt(n.init)
                    visit_stmt(n.assign)
                    unknown()
                }
                &ast::SelectStmt => {
                    unknown()
                }
                &ast::ForStmt as n => {
                    visit_stmt(n.init)
                    visit_expr(n.cond)
                    unknown()
                }
                &ast::RangeStmt as n => {
                    visit_expr(n.x)
                    unknown()
                }
                &ast::EmptyStmt | &ast::BadStmt => {
                }
                nil => {
                }
                _ => {
                    panic(n)
                }
            }
        }
        return true
    }
    visit_stmt(body)
    return effects
}
