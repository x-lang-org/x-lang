// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/bloop.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let b_loop_analyzer = &analysis::Analyzer {
    name: "bloop",
    doc: analyzerutil::must_extract_doc(doc, "bloop"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: bloop,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#bloop",
}

// bloop updates benchmarks that use "for range b.N", replacing it
// with go1.24's b.Loop() and eliminating any preceding
// b.{Start,Stop,Reset}Timer calls.
// Variants:
// for i := 0; i < b.N; i++ {}  =>   for b.Loop() {}
// for range b.N {}
function bloop(pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "testing") {
        return (nil, nil)
    }
    let index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let mutable info = pass.types_info
    let edits = function(cur_loop: inspector::Cursor, b: ast::Expr, start: token::Pos, end: token::Pos) -> [analysis::TextEdit] {
        let mutable edits: [analysis::TextEdit] = nil
        let (cur_fn, _) = enclosing_func(cur_loop)
        let filter: [ast::Node] = [nil as &ast::ExprStmt, nil as &ast::FuncLit]
        cur_fn.inspect(filter, function(cur: inspector::Cursor) -> boolean {
            let node = cur.node()
            if is<&ast::FuncLit>(node) {
                return false
            }
            let mutable stmt = assert_as<&ast::ExprStmt>(node)
            if stmt.pos() > start {
                return false
            }
            {
                let (call, ok) = try_as<&ast::CallExpr>(stmt.x)
                if ok {
                    let obj = typeutil::callee(info, call)
                    if typesinternal::is_method_named(obj, "testing", "B", "StopTimer", "StartTimer", "ResetTimer") {
                        edits = edits.appending(analysis::TextEdit { pos: stmt.pos(), end: stmt.end() })
                    }
                }
            }
            return true
        })
        return edits.appending(analysis::TextEdit { pos: start, end: end, new_text: fmt::appendf(nil, "%s.Loop()", astutil::format(pass.fset, b)) })
    }
    let loops: [ast::Node] = [nil as &ast::ForStmt, nil as &ast::RangeStmt]
    for cur_file in files_using_go_version(pass, versions::GO1_24) {
        for cur_loop in cur_file.preorder(loops...) {
            when cur_loop.node() is {
                &ast::ForStmt as n => {
                    {
                        let (cmp, ok) = try_as<&ast::BinaryExpr>(n.cond)
                        if ok and cmp.op == token::LSS {
                            {
                                let (sel, ok) = try_as<&ast::SelectorExpr>(cmp.y)
                                if ok and sel.sel.name == "N" and typesinternal::is_pointer_to_named(info.type_of(sel.x), "testing", "B") and uses_benchmark_n_once(cur_loop, info) {
                                    let mutable del_start = n.cond.pos()
                                    let mutable del_end = n.cond.end()
                                    let (body, _) = cur_loop.last_child()
                                    {
                                        let v = is_increment_loop(info, n)
                                        if v != nil and not uses(index, body, v) {
                                            (del_start, del_end) = (n.init.pos(), n.post.end())
                                        }
                                    }
                                    pass.report(analysis::Diagnostic {
                                        pos: n.cond.pos(),
                                        end: n.cond.end(),
                                        message: "b.N can be modernized using b.Loop()",
                                        suggested_fixes: [analysis::SuggestedFix { message: "Replace b.N with b.Loop()", text_edits: edits(cur_loop, sel.x, del_start, del_end) }],
                                    })
                                }
                            }
                        }
                    }
                }
                &ast::RangeStmt as n => {
                    {
                        let (sel, ok) = try_as<&ast::SelectorExpr>(n.x)
                        if ok and n.key == nil and n.value == nil and sel.sel.name == "N" and typesinternal::is_pointer_to_named(info.type_of(sel.x), "testing", "B") and uses_benchmark_n_once(cur_loop, info) {
                            pass.report(analysis::Diagnostic {
                                pos: n.range,
                                end: n.x.end(),
                                message: "b.N can be modernized using b.Loop()",
                                suggested_fixes: [analysis::SuggestedFix { message: "Replace b.N with b.Loop()", text_edits: edits(cur_loop, sel.x, n.range, n.x.end()) }],
                            })
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}

// uses reports whether the subtree cur contains a use of obj.
function uses(mutable index: &typeindex::Index, cur: inspector::Cursor, obj: types::Object) -> boolean {
    for use in index.uses(obj) {
        if cur.contains(use) {
            return true
        }
    }
    return false
}

// enclosing_func returns the cursor for the innermost Func{Decl,Lit}
// that encloses c, if any.
function enclosing_func(c: inspector::Cursor) -> (inspector::Cursor, boolean) {
    return moreiters::first(c.enclosing(nil as &ast::FuncDecl, nil as &ast::FuncLit))
}

// uses_benchmark_n_once reports whether a b.N loop should be modernized to b.Loop().
// Only modernize loops that are:
// 1. Directly in a benchmark function (not in nested functions)
// - b.Loop() must be called in the same task as the benchmark function
// - Function literals are often used with tasks (go func(){...})
// 2. The only b.N loop in that benchmark function
// - b.Loop() can only be called once per benchmark execution
// - Multiple calls result in "B.Loop called with timer stopped" error
// - Multiple loops may have complex interdependencies that are hard to analyze
function uses_benchmark_n_once(c: inspector::Cursor, mutable info: &types::Info) -> boolean {
    let (cur_func, mutable ok) = enclosing_func(c)
    if not ok {
        return false
    }
    let mutable fdecl: &ast::FuncDecl = nil
    (fdecl, ok) = try_as<&ast::FuncDecl>(cur_func.node())
    if not ok {
        return false
    }
    if not is_benchmark_func(fdecl) {
        return false
    }
    let mutable bn_ref_count = 0
    let filter: [ast::Node] = [nil as &ast::SelectorExpr]
    cur_func.inspect(filter, function(cur: inspector::Cursor) -> boolean {
        let sel = assert_as<&ast::SelectorExpr>(cur.node())
        if sel.sel.name == "N" and typesinternal::is_pointer_to_named(info.type_of(sel.x), "testing", "B") {
            bn_ref_count += 1
        }
        return true
    })
    return bn_ref_count == 1
}

// is_benchmark_func reports whether f is a benchmark function.
function is_benchmark_func(mutable f: &ast::FuncDecl) -> boolean {
    return f.recv == nil and f.name != nil and f.name.is_exported() and strings::has_prefix(f.name.name, "Benchmark") and f.type.params != nil and f.type.params.list.length() == 1
}

// is_increment_loop reports whether loop has the form "for i := 0; ...; i++ { ... }",
// and if so, it returns the symbol for the index variable.
function is_increment_loop(info: &types::Info, loop_count: &ast::ForStmt) -> &types::Var {
    {
        let (assign, ok) = try_as<&ast::AssignStmt>(loop_count.init)
        if ok and assign.tok == token::DEFINE and assign.rhs.length() == 1 and is_zero_int_const(info, assign.rhs[0]) and is<&ast::IncDecStmt>(loop_count.post) and (assert_as<&ast::IncDecStmt>(loop_count.post)).tok == token::INC and astutil::equal_syntax((assert_as<&ast::IncDecStmt>(loop_count.post)).x, assign.lhs[0]) {
            return assert_as<&types::Var>(info.defs[assert_as<&ast::Ident>(assign.lhs[0])])
        }
    }
    return nil
}
