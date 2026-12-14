// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/unreachable/unreachable.go
module unreachable

import embed as _
import go.ast
import go.token
import log
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/refactor"

//go:embed doc.go
let mutable doc: string

export let analyzer = &analysis::Analyzer {
    name: "unreachable",
    doc: analyzerutil::must_extract_doc(doc, "unreachable"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/unreachable",
    requires: [inspect::analyzer],
    run_despite_errors: true,
    run: run,
}

function run(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::FuncDecl, nil as &ast::FuncLit]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let mutable body: &ast::BlockStmt = nil
        when n is {
            &ast::FuncDecl as n => {
                body = n.body
            }
            &ast::FuncLit as n => {
                body = n.body
            }
        }
        if body == nil {
            return
        }
        let mutable d = &DeadState {
            pass: pass,
            has_break: ({ast::Stmt: boolean})::new(),
            has_goto: ({string: boolean})::new(),
            labels: ({string: ast::Stmt})::new(),
        }
        d.find_labels(body)
        d.reachable = true
        d.find_dead(body)
    })
    return (nil, nil)
}

struct DeadState {
    pass: &analysis::Pass,
    has_break: {ast::Stmt: boolean},
    has_goto: {string: boolean},
    labels: {string: ast::Stmt},
    break_target: ast::Stmt,
    reachable: boolean,
}

// DeadState.find_labels gathers information about the labels defined and used by stmt
// and about which statements break, whether a label is involved or not.
function (mutable d: &DeadState).find_labels(stmt: ast::Stmt) {
    {
        let x = stmt
        when x is {
            _ => {
                log::fatalf("%s: internal error in findLabels: unexpected statement %T", d.pass.fset.position(x.pos()), x)
            }
            &ast::AssignStmt | &ast::BadStmt | &ast::DeclStmt | &ast::DeferStmt | &ast::EmptyStmt | &ast::ExprStmt | &ast::GoStmt | &ast::IncDecStmt | &ast::ReturnStmt | &ast::SendStmt => {
            }
            &ast::BlockStmt as x => {
                for stmt in x.list {
                    d.find_labels(stmt)
                }
            }
            &ast::BranchStmt as x => {
                when x.tok is {
                    token::GOTO => {
                        if x.label != nil {
                            d.has_goto[x.label.name] = true
                        }
                    }
                    token::BREAK => {
                        let mutable stmt = d.break_target
                        if x.label != nil {
                            stmt = d.labels[x.label.name]
                        }
                        if stmt != nil {
                            d.has_break[stmt] = true
                        }
                    }
                }
            }
            &ast::IfStmt as x => {
                d.find_labels(x.body)
                if x.else != nil {
                    d.find_labels(x.else)
                }
            }
            &ast::LabeledStmt as x => {
                d.labels[x.label.name] = x.stmt
                d.find_labels(x.stmt)
            }
            &ast::ForStmt as x => {
                let outer = d.break_target
                d.break_target = x
                d.find_labels(x.body)
                d.break_target = outer
            }
            &ast::RangeStmt as x => {
                let outer = d.break_target
                d.break_target = x
                d.find_labels(x.body)
                d.break_target = outer
            }
            &ast::SelectStmt as x => {
                let outer = d.break_target
                d.break_target = x
                d.find_labels(x.body)
                d.break_target = outer
            }
            &ast::SwitchStmt as x => {
                let outer = d.break_target
                d.break_target = x
                d.find_labels(x.body)
                d.break_target = outer
            }
            &ast::TypeSwitchStmt as x => {
                let outer = d.break_target
                d.break_target = x
                d.find_labels(x.body)
                d.break_target = outer
            }
            &ast::CommClause as x => {
                for stmt in x.body {
                    d.find_labels(stmt)
                }
            }
            &ast::CaseClause as x => {
                for stmt in x.body {
                    d.find_labels(stmt)
                }
            }
        }
    }
}

// DeadState.find_dead walks the statement looking for dead code.
// If d.reachable is false on entry, stmt itself is dead.
// When findDead returns, d.reachable tells whether the
// statement following stmt is reachable.
function (mutable d: &DeadState).find_dead(stmt: ast::Stmt) {
    {
        let (x, is_label) = try_as<&ast::LabeledStmt>(stmt)
        if is_label and d.has_goto[x.label.name] {
            d.reachable = true
        }
    }
    if not d.reachable {
        when stmt is {
            &ast::EmptyStmt => {
            }
            _ => {
                let mutable inspect = assert_as<&inspector::Inspector>(d.pass.result_of[inspect::analyzer])
                let (cur_stmt, _) = inspect.root().find_node(stmt)
                let tok_file = d.pass.fset.file(stmt.pos())
                d.pass.report(analysis::Diagnostic {
                    pos: stmt.pos(),
                    end: stmt.end(),
                    message: "unreachable code",
                    suggested_fixes: [analysis::SuggestedFix { message: "Remove", text_edits: refactor::delete_stmt(tok_file, cur_stmt) }],
                })
                d.reachable = true
            }
        }
    }
    {
        let x = stmt
        when x is {
            _ => {
                log::fatalf("%s: internal error in findDead: unexpected statement %T", d.pass.fset.position(x.pos()), x)
            }
            &ast::AssignStmt | &ast::BadStmt | &ast::DeclStmt | &ast::DeferStmt | &ast::EmptyStmt | &ast::GoStmt | &ast::IncDecStmt | &ast::SendStmt => {
            }
            &ast::BlockStmt as x => {
                for stmt in x.list {
                    d.find_dead(stmt)
                }
            }
            &ast::BranchStmt as x => {
                when x.tok is {
                    token::BREAK | token::GOTO | token::FALLTHROUGH => {
                        d.reachable = false
                    }
                    token::CONTINUE => {
                        d.reachable = false
                    }
                }
            }
            &ast::ExprStmt as x => {
                let (call, ok) = try_as<&ast::CallExpr>(x.x)
                if ok {
                    let (name, ok) = try_as<&ast::Ident>(call.fun)
                    if ok and name.name == "panic" and name.obj == nil {
                        d.reachable = false
                    }
                }
            }
            &ast::ForStmt as x => {
                d.find_dead(x.body)
                d.reachable = x.cond != nil or d.has_break[x]
            }
            &ast::IfStmt as x => {
                d.find_dead(x.body)
                if x.else != nil {
                    let r = d.reachable
                    d.reachable = true
                    d.find_dead(x.else)
                    d.reachable = d.reachable or r
                } else {
                    d.reachable = true
                }
            }
            &ast::LabeledStmt as x => {
                d.find_dead(x.stmt)
            }
            &ast::RangeStmt as x => {
                d.find_dead(x.body)
                d.reachable = true
            }
            &ast::ReturnStmt => {
                d.reachable = false
            }
            &ast::SelectStmt as x => {
                let mutable any_reachable = false
                for comm in x.body.list {
                    d.reachable = true
                    for stmt in (assert_as<&ast::CommClause>(comm)).body {
                        d.find_dead(stmt)
                    }
                    any_reachable = any_reachable or d.reachable
                }
                d.reachable = any_reachable or d.has_break[x]
            }
            &ast::SwitchStmt as x => {
                let mutable any_reachable = false
                let mutable has_default = false
                for cas in x.body.list {
                    let cc = assert_as<&ast::CaseClause>(cas)
                    if cc.list == nil {
                        has_default = true
                    }
                    d.reachable = true
                    for stmt in cc.body {
                        d.find_dead(stmt)
                    }
                    any_reachable = any_reachable or d.reachable
                }
                d.reachable = any_reachable or d.has_break[x] or not has_default
            }
            &ast::TypeSwitchStmt as x => {
                let mutable any_reachable = false
                let mutable has_default = false
                for cas in x.body.list {
                    let cc = assert_as<&ast::CaseClause>(cas)
                    if cc.list == nil {
                        has_default = true
                    }
                    d.reachable = true
                    for stmt in cc.body {
                        d.find_dead(stmt)
                    }
                    any_reachable = any_reachable or d.reachable
                }
                d.reachable = any_reachable or d.has_break[x] or not has_default
            }
        }
    }
}
