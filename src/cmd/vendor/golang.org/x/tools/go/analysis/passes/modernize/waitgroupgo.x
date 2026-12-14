// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/waitgroupgo.go
module modernize

import bytes
import fmt
import go.ast
import go.printer
import slices
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"
import "golang.org/x/tools/go/ast/inspector"

export let wait_group_go_analyzer = &analysis::Analyzer {
    name: "waitgroupgo",
    doc: analyzerutil::must_extract_doc(doc, "waitgroupgo"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: waitgroup,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#waitgroupgo",
}

// The waitgroupgo pass replaces old more complex code with
// go1.25 added API WaitGroup.Go.
// Patterns:
// 1. wg.Add(1); go func() { defer wg.Done(); ... }()
// =>
// wg.Go(go func() { ... })
// 2. wg.Add(1); go func() { ...; wg.Done() }()
// =>
// wg.Go(go func() { ... })
// The wg.Done must occur within the first statement of the block in a
// defer format or last statement of the block, and the offered fix
// only removes the first/last wg.Done call. It doesn't fix existing
// wrong usage of sync.WaitGroup.
// The use of WaitGroup.Go in pattern 1 implicitly introduces a
// 'defer', which may change the behavior in the case of panic from
// the "..." logic. In this instance, the change is safe: before and
// after the transformation, an unhandled panic inevitably results in
// a fatal crash. The fact that the transformed code calls wg.Done()
// before the crash doesn't materially change anything. (If Done had
// other effects, or blocked, or if WaitGroup.Go propagated panics
// from child to parent task, the argument would be different.)
function waitgroup(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    let sync_wait_group_add = index.selection("sync", "WaitGroup", "Add")
    let sync_wait_group_done = index.selection("sync", "WaitGroup", "Done")
    if not index.used(sync_wait_group_done) {
        return (nil, nil)
    }
    for cur_add_call in index.calls(sync_wait_group_add) {
        let add_call = assert_as<&ast::CallExpr>(cur_add_call.node())
        if not is_int_literal(info, add_call.args[0], 1) {
            continue
        }
        let add_call_recv = (assert_as<&ast::SelectorExpr>(ast::unparen(add_call.fun))).x
        let cur_add_stmt = cur_add_call.parent()
        if not is<&ast::ExprStmt>(cur_add_stmt.node()) {
            continue
        }
        let (cur_next, mutable ok) = cur_add_call.parent().next_sibling()
        if not ok {
            continue
        }
        let mutable go_stmt: &ast::GoStmt = nil
        (go_stmt, ok) = try_as<&ast::GoStmt>(cur_next.node())
        if not ok {
            continue
        }
        let mutable lit: &ast::FuncLit = nil
        (lit, ok) = try_as<&ast::FuncLit>(go_stmt.call.fun)
        if not ok or go_stmt.call.args.length() != 0 {
            continue
        }
        if lit.type.results != nil and lit.type.results.list.length() > 0 {
            continue
        }
        let list = lit.body.list
        if list.length() == 0 {
            continue
        }
        let mutable done_stmt: ast::Stmt = nil
        {
            let (defer_stmt, ok) = try_as<&ast::DeferStmt>(list[0])
            if ok and typeutil::callee(info, defer_stmt.call) == sync_wait_group_done and astutil::equal_syntax((assert_as<&ast::SelectorExpr>(ast::unparen(defer_stmt.call.fun))).x, add_call_recv) {
                done_stmt = defer_stmt
            } else {
                {
                    let (last_stmt, ok) = try_as<&ast::ExprStmt>(list[list.length() - 1])
                    if ok {
                        {
                            let (done_call, ok) = try_as<&ast::CallExpr>(last_stmt.x)
                            if ok and typeutil::callee(info, done_call) == sync_wait_group_done and astutil::equal_syntax((assert_as<&ast::SelectorExpr>(ast::unparen(done_call.fun))).x, add_call_recv) {
                                done_stmt = last_stmt
                            }
                        }
                    }
                }
            }
        }
        if done_stmt == nil {
            continue
        }
        let mutable cur_done_stmt = inspector::Cursor {}
        (cur_done_stmt, ok) = cur_next.find_node(done_stmt)
        if not ok {
            panic("can't find Cursor for 'done' statement")
        }
        let mutable file = astutil::enclosing_file(cur_add_call)
        if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_25) {
            continue
        }
        let tok_file = pass.fset.file(file.pos())
        let mutable add_call_recv_text = bytes::Buffer {}
        let err = printer::fprint(&add_call_recv_text, pass.fset, add_call_recv)
        if err != nil {
            continue
        }
        pass.report(analysis::Diagnostic {
            pos: go_stmt.pos(),
            end: lit.type.end(),
            message: "Goroutine creation can be simplified using WaitGroup.Go",
            suggested_fixes: [analysis::SuggestedFix { message: "Simplify by using WaitGroup.Go", text_edits: slices::concat(refactor::delete_stmt(tok_file, cur_add_stmt), refactor::delete_stmt(tok_file, cur_done_stmt), [analysis::TextEdit { pos: go_stmt.pos(), end: go_stmt.call.pos(), new_text: fmt::appendf(nil, "%s.Go(", add_call_recv_text.string()) }, analysis::TextEdit { pos: go_stmt.call.lparen, end: go_stmt.call.rparen }]) }],
        })
    }
    return (nil, nil)
}
