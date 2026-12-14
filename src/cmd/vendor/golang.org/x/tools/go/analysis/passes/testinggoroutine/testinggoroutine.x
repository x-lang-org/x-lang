// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/testinggoroutine/testinggoroutine.go
module testinggoroutine

import embed as _
import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

let mutable report_subtest: boolean = false

function init() {
    analyzer.flags.bool_var(&report_subtest, "subtest", false, "whether to check if t.Run subtest is terminated correctly; experimental")
}

export let mutable analyzer = &analysis::Analyzer {
    name: "testinggoroutine",
    doc: analyzerutil::must_extract_doc(doc, "testinggoroutine"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/testinggoroutine",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    if not typesinternal::imports(pass.pkg, "testing") {
        return (nil, nil)
    }
    let to_decl = local_function_decls(pass.types_info, pass.files)
    let mutable asyncs = ({ast::Node: [&AsyncCall]})::new()
    let mutable regions: [ast::Node] = nil
    let add_call = function(c: &AsyncCall) {
        if c != nil {
            let r = c.region
            if asyncs[r] == nil {
                regions = regions.appending(r)
            }
            asyncs[r] = asyncs[r].appending(c)
        }
    }
    inspect.nodes([nil as &ast::FuncDecl, nil as &ast::GoStmt, nil as &ast::CallExpr], function(node: ast::Node, push: boolean) -> boolean {
        if not push {
            return false
        }
        when node is {
            &ast::FuncDecl as node => {
                return has_benchmark_or_test_params(node)
            }
            &ast::GoStmt as node => {
                let c = go_async_call(pass.types_info, node, to_decl)
                add_call(c)
            }
            &ast::CallExpr as node => {
                let c = t_run_async_call(pass.types_info, node)
                add_call(c)
            }
        }
        return true
    })
    for region in regions {
        ast::inspect(region, function(n: ast::Node) -> boolean {
            if n == region {
                return true
            } else if asyncs[n] != nil {
                return false
            }
            let (call, ok) = try_as<&ast::CallExpr>(n)
            if not ok {
                return true
            }
            let (mutable x, sel, fn) = forbidden_method(pass.types_info, call)
            if x == nil {
                return true
            }
            for e in asyncs[region] {
                if not within_scope(e.scope, x) {
                    let forbidden = format_method(sel, fn)
                    let mutable context: string = ""
                    let mutable where: analysis::Range = e.async
                    {
                        let (_, local) = try_as<&ast::FuncLit>(e.fun)
                        if local {
                            where = call
                        } else {
                            {
                                let (id, ok) = try_as<&ast::Ident>(e.fun)
                                if ok {
                                    context = fmt::sprintf(" (%s calls %s)", id.name, forbidden)
                                }
                            }
                        }
                    }
                    {
                        let (_, ok) = try_as<&ast::GoStmt>(e.async)
                        if ok {
                            pass.report_rangef(where, "call to %s from a non-test goroutine%s", forbidden, context)
                        } else if report_subtest {
                            pass.report_rangef(where, "call to %s on %s defined outside of the subtest%s", forbidden, x.object.name(), context)
                        }
                    }
                }
            }
            return true
        })
    }
    return (nil, nil)
}

function has_benchmark_or_test_params(fn_decl: &ast::FuncDecl) -> boolean {
    let params = fn_decl.type.params.list
    for param in params {
        {
            let (_, ok) = type_is_testing_dot_t_or_b(param.type)
            if ok {
                return true
            }
        }
    }
    return false
}

function type_is_testing_dot_t_or_b(expr: ast::Expr) -> (string, boolean) {
    let (star_expr, mutable ok) = try_as<&ast::StarExpr>(expr)
    if not ok {
        return ("", false)
    }
    let mutable sel_expr: &ast::SelectorExpr = nil
    (sel_expr, ok) = try_as<&ast::SelectorExpr>(star_expr.x)
    if not ok {
        return ("", false)
    }
    let var_pkg = assert_as<&ast::Ident>(sel_expr.x)
    if var_pkg.name != "testing" {
        return ("", false)
    }
    let var_type_name = sel_expr.sel.name
    ok = var_type_name == "B" or var_type_name == "T"
    return (var_type_name, ok)
}

// AsyncCall describes a region of code that needs to be checked for
// t.Forbidden() calls as it is started asynchronously from an async
// node go fun() or t.Run(name, fun).
struct AsyncCall {
    region: ast::Node,
    async: ast::Node,
    scope: ast::Node,
    fun: ast::Expr,
}

// within_scope returns true if x.Pos() is in [scope.Pos(), scope.End()].
function within_scope(scope: ast::Node, mutable x: &types::Var) -> boolean {
    if scope != nil {
        return x.object.pos() != token::NO_POS and scope.pos() <= x.object.pos() and x.object.pos() <= scope.end()
    }
    return false
}

// go_async_call returns the extent of a call from a go fun() statement.
function go_async_call(info: &types::Info, go_stmt: &ast::GoStmt, to_decl: (&types::Func) -> &ast::FuncDecl) -> &AsyncCall {
    let call = go_stmt.call
    let fun = ast::unparen(call.fun)
    {
        let id = typesinternal::used_ident(info, fun)
        if id != nil {
            {
                let lit = func_lit_in_scope(id)
                if lit != nil {
                    return &AsyncCall { region: lit, async: go_stmt, scope: nil, fun: fun }
                }
            }
        }
    }
    {
        let fn = typeutil::static_callee(info, call)
        if fn != nil {
            {
                let decl = to_decl(fn)
                if decl != nil {
                    return &AsyncCall { region: decl, async: go_stmt, scope: nil, fun: fun }
                }
            }
        }
    }
    return &AsyncCall { region: go_stmt, async: go_stmt, scope: nil, fun: fun }
}

// t_run_async_call returns the extent of a call from a t.Run("name", fun) expression.
function t_run_async_call(info: &types::Info, call: &ast::CallExpr) -> &AsyncCall {
    if call.args.length() != 2 {
        return nil
    }
    let run = typeutil::callee(info, call)
    {
        let (run, ok) = try_as<&types::Func>(run)
        if not ok or not is_method_named(run, "testing", "Run") {
            return nil
        }
    }
    let fun = ast::unparen(call.args[1])
    {
        let (lit, ok) = try_as<&ast::FuncLit>(fun)
        if ok {
            return &AsyncCall { region: lit, async: call, scope: lit, fun: fun }
        }
    }
    {
        let id = typesinternal::used_ident(info, fun)
        if id != nil {
            {
                let lit = func_lit_in_scope(id)
                if lit != nil {
                    return &AsyncCall { region: lit, async: call, scope: lit, fun: fun }
                }
            }
        }
    }
    return &AsyncCall { region: call, async: call, scope: fun, fun: fun }
}

let forbidden = ["FailNow", "Fatal", "Fatalf", "Skip", "Skipf", "SkipNow"]

// forbidden_method decomposes a call x.m() into (x, x.m, m) where
// x is a variable, x.m is a selection, and m is the static callee m.
// Returns (nil, nil, nil) if call is not of this form.
function forbidden_method(info: &types::Info, call: &ast::CallExpr) -> (&types::Var, &types::Selection, &types::Func) {
    let fun = ast::unparen(call.fun)
    let (sel_expr, ok) = try_as<&ast::SelectorExpr>(fun)
    if not ok {
        return (nil, nil, nil)
    }
    let mutable sel = info.selections[sel_expr]
    if sel == nil {
        return (nil, nil, nil)
    }
    let mutable x: &types::Var = nil
    {
        let (id, ok) = try_as<&ast::Ident>(ast::unparen(sel_expr.x))
        if ok {
            (x, _) = try_as<&types::Var>(info.uses[id])
        }
    }
    if x == nil {
        return (nil, nil, nil)
    }
    let (fn, _) = try_as<&types::Func>(sel.obj())
    if fn == nil or not is_method_named(fn, "testing", forbidden...) {
        return (nil, nil, nil)
    }
    return (x, sel, fn)
}

function format_method(mutable sel: &types::Selection, mutable fn: &types::Func) -> string {
    let mutable ptr: string = ""
    let mutable rtype = sel.recv()
    {
        let (mutable p, ok) = try_as<&types::Pointer>(types::unalias(rtype))
        if ok {
            ptr = "*"
            rtype = p.elem()
        }
    }
    return fmt::sprintf("(%s%s).%s", ptr, rtype.string(), fn.object.name())
}
