// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/loopclosure/loopclosure.go
module loopclosure

import embed as _
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

//go:embed doc.go
let mutable doc: string

export let analyzer = &analysis::Analyzer {
    name: "loopclosure",
    doc: analyzerutil::must_extract_doc(doc, "loopclosure"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/loopclosure",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::File, nil as &ast::RangeStmt, nil as &ast::ForStmt]
    inspect.nodes(node_filter, function(n: ast::Node, push: boolean) -> boolean {
        if not push {
            return true
        }
        let mutable vars: [types::Object] = nil
        let add_var = function(expr: ast::Expr) {
            {
                let (id, _) = try_as<&ast::Ident>(expr)
                if id != nil {
                    {
                        let obj = pass.types_info.object_of(id)
                        if obj != nil {
                            vars = vars.appending(obj)
                        }
                    }
                }
            }
        }
        let mutable body: &ast::BlockStmt = nil
        when n is {
            &ast::File as n => {
                return not analyzerutil::file_uses_go_version(pass, n, versions::GO1_22)
            }
            &ast::RangeStmt as n => {
                body = n.body
                add_var(n.key)
                add_var(n.value)
            }
            &ast::ForStmt as n => {
                body = n.body
                when n.post is {
                    &ast::AssignStmt as post => {
                        for lhs in post.lhs {
                            add_var(lhs)
                        }
                    }
                    &ast::IncDecStmt as post => {
                        add_var(post.x)
                    }
                }
            }
        }
        if vars == nil {
            return true
        }
        for_each_last_stmt(body.list, function(last: ast::Stmt) {
            let mutable stmts: [ast::Stmt] = nil
            when last is {
                &ast::GoStmt as s => {
                    stmts = lit_stmts(s.call.fun)
                }
                &ast::DeferStmt as s => {
                    stmts = lit_stmts(s.call.fun)
                }
                &ast::ExprStmt as s => {
                    {
                        let (call, ok) = try_as<&ast::CallExpr>(s.x)
                        if ok {
                            stmts = lit_stmts(go_invoke(pass.types_info, call))
                        }
                    }
                }
            }
            for stmt in stmts {
                report_captured(pass, vars, stmt)
            }
        })
        for s in body.list {
            when s is {
                &ast::ExprStmt as s => {
                    {
                        let (call, ok) = try_as<&ast::CallExpr>(s.x)
                        if ok {
                            for stmt in parallel_subtest(pass.types_info, call) {
                                report_captured(pass, vars, stmt)
                            }
                        }
                    }
                }
            }
        }
        return true
    })
    return (nil, nil)
}

// report_captured reports a diagnostic stating a loop variable
// has been captured by a func literal if checkStmt has escaping
// references to vars. vars is expected to be variables updated by a loop statement,
// and checkStmt is expected to be a statements from the body of a func literal in the loop.
function report_captured(mutable pass: &analysis::Pass, vars: [types::Object], check_stmt: ast::Stmt) {
    ast::inspect(check_stmt, function(n: ast::Node) -> boolean {
        let (id, ok) = try_as<&ast::Ident>(n)
        if not ok {
            return true
        }
        let obj = pass.types_info.uses[id]
        if obj == nil {
            return true
        }
        for v in vars {
            if v == obj {
                pass.report_rangef(id, "loop variable %s captured by func literal", id.name)
            }
        }
        return true
    })
}

// for_each_last_stmt calls onLast on each "last" statement in a list of statements.
// "Last" is defined recursively so, for example, if the last statement is
// a switch statement, then each switch case is also visited to examine
// its last statements.
function for_each_last_stmt(stmts: [ast::Stmt], on_last: (ast::Stmt) -> unit) {
    if stmts.length() == 0 {
        return
    }
    let s = stmts[stmts.length() - 1]
    {
        let s = s
        when s is {
            &ast::IfStmt as s => {
                label 'loop:
                loop {
                    for_each_last_stmt(s.body.list, on_last)
                    when s.else is {
                        &ast::BlockStmt as e => {
                            for_each_last_stmt(e.list, on_last)
                            break 'loop
                        }
                        &ast::IfStmt as e => {
                            s = e
                        }
                        nil => {
                            break 'loop
                        }
                    }
                }
            }
            &ast::ForStmt as s => {
                for_each_last_stmt(s.body.list, on_last)
            }
            &ast::RangeStmt as s => {
                for_each_last_stmt(s.body.list, on_last)
            }
            &ast::SwitchStmt as s => {
                for c in s.body.list {
                    let cc = assert_as<&ast::CaseClause>(c)
                    for_each_last_stmt(cc.body, on_last)
                }
            }
            &ast::TypeSwitchStmt as s => {
                for c in s.body.list {
                    let cc = assert_as<&ast::CaseClause>(c)
                    for_each_last_stmt(cc.body, on_last)
                }
            }
            &ast::SelectStmt as s => {
                for c in s.body.list {
                    let cc = assert_as<&ast::CommClause>(c)
                    for_each_last_stmt(cc.body, on_last)
                }
            }
            _ => {
                on_last(s)
            }
        }
    }
}

// lit_stmts returns all statements from the function body of a function
// literal.
// If fun is not a function literal, it returns nil.
function lit_stmts(fun: ast::Expr) -> [ast::Stmt] {
    let (lit, _) = try_as<&ast::FuncLit>(fun)
    if lit == nil {
        return nil
    }
    return lit.body.list
}

// go_invoke returns a function expression that would be called asynchronously
// (but not awaited) in another task as a consequence of the call.
// For example, given the g.Go call below, it returns the function literal expression.
// import "sync/errgroup"
// var g errgroup.Group
// g.Go(func() error { ... })
// Currently only "golang.org/x/sync/errgroup.Group()" is considered.
function go_invoke(info: &types::Info, call: &ast::CallExpr) -> ast::Expr {
    if not is_method_call(info, call, "golang.org/x/sync/errgroup", "Group", "Go") {
        return nil
    }
    return call.args[0]
}

// parallel_subtest returns statements that can be easily proven to execute
// concurrently via the go test runner, as t.Run has been invoked with a
// function literal that calls t.Parallel.
// In practice, users rely on the fact that statements before the call to
// t.Parallel are synchronous. For example by declaring test := test inside the
// function literal, but before the call to t.Parallel.
// Therefore, we only flag references in statements that are obviously
// dominated by a call to t.Parallel. As a simple heuristic, we only consider
// statements following the final labeled statement in the function body, to
// avoid scenarios where a jump would cause either the call to t.Parallel or
// the problematic reference to be skipped.
// import "testing"
// func TestFoo(t *testing.T) {
// tests := []int{0, 1, 2}
// for i, test := range tests {
// t.Run("subtest", func(t *testing.T) {
// println(i, test) // OK
// t.Parallel()
// println(i, test) // Not OK
// })
// }
// }
function parallel_subtest(info: &types::Info, call: &ast::CallExpr) -> [ast::Stmt] {
    if not is_method_call(info, call, "testing", "T", "Run") {
        return nil
    }
    if call.args.length() != 2 {
        return nil
    }
    let (lit, _) = try_as<&ast::FuncLit>(call.args[1])
    if lit == nil {
        return nil
    }
    if lit.type.params.list[0].names.length() == 0 {
        return nil
    }
    let t_obj = info.defs[lit.type.params.list[0].names[0]]
    if t_obj == nil {
        return nil
    }
    let mutable stmts: [ast::Stmt] = nil
    let mutable after_parallel = false
    for stmt in lit.body.list {
        let (stmt, labeled) = unlabel(stmt)
        if labeled {
            stmts = nil
            after_parallel = false
        }
        if after_parallel {
            stmts = stmts.appending(stmt)
            continue
        }
        let (expr_stmt, mutable ok) = try_as<&ast::ExprStmt>(stmt)
        if not ok {
            continue
        }
        let mutable call: &ast::CallExpr = nil
        (call, ok) = try_as<&ast::CallExpr>(expr_stmt.x)
        if not ok {
            continue
        }
        if is_method_call(info, call, "testing", "T", "Parallel") {
            let (x, _) = try_as<&ast::SelectorExpr>(call.fun)
            if x == nil {
                continue
            }
            let (id, _) = try_as<&ast::Ident>(x.x)
            if id == nil {
                continue
            }
            if info.uses[id] == t_obj {
                after_parallel = true
            }
        }
    }
    return stmts
}

// unlabel returns the inner statement for the possibly labeled statement stmt,
// stripping any (possibly nested) *ast.LabeledStmt wrapper.
// The second result reports whether stmt was an *ast.LabeledStmt.
function unlabel(mutable stmt: ast::Stmt) -> (ast::Stmt, boolean) {
    let mutable labeled = false
    loop {
        let (label_stmt, ok) = try_as<&ast::LabeledStmt>(stmt)
        if not ok {
            return (stmt, labeled)
        }
        labeled = true
        stmt = label_stmt.stmt
    }
}

function is_method_call(info: &types::Info, call: &ast::CallExpr, pkg_path: string, type_name: string, method: string) -> boolean {
    return typesinternal::is_method_named(typeutil::callee(info, call), pkg_path, type_name, method)
}
