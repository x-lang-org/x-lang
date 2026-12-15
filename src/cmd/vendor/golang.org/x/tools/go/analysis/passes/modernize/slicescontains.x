// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/slicescontains.x
module modernize

import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typeparams"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let slices_contains_analyzer = &analysis::Analyzer {
    name: "slicescontains",
    doc: analyzerutil::must_extract_doc(doc, "slicescontains"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: slicescontains,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#slicescontains",
}

// The slicescontains pass identifies loops that can be replaced by a
// call to slices.Contains{,Func}. For example:
// for i, elem := range s {
// if elem == needle {
// ...
// break
// }
// }
// =>
// if slices.Contains(s, needle) { ... }
// Variants:
// - if the if-condition is f(elem), the replacement
// uses slices.ContainsFunc(s, f).
// - if the if-body is "return true" and the fallthrough
// statement is "return false" (or vice versa), the
// loop becomes "return [!]slices.Contains(...)".
// - if the if-body is "found = true" and the previous
// statement is "found = false" (or vice versa), the
// loop becomes "found = [!]slices.Contains(...)".
// It rejects candidates whose needle/predicate expression from the if-statement
// has side effects to avoid changes in program behavior.
function slicescontains(pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "slices", "runtime") {
        return (nil, nil)
    }
    let index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let mutable info = pass.types_info
    let check = function(file: &ast::File, cur_range: inspector::Cursor) {
        let mutable rng = assert_as<&ast::RangeStmt>(cur_range.node())
        let mutable if_stmt = assert_as<&ast::IfStmt>(rng.body.list[0])
        let is_slice_elem = function(e: ast::Expr) -> boolean {
            if rng.value != nil and astutil::equal_syntax(e, rng.value) {
                return true
            }
            {
                let (x, ok) = try_as<&ast::IndexExpr>(e)
                if ok and astutil::equal_syntax(x.x, rng.x) and astutil::equal_syntax(x.index, rng.key) {
                    return true
                }
            }
            return false
        }
        let mutable func_name: string = ""
        let mutable arg2: ast::Expr = nil
        when if_stmt.cond is {
            &ast::BinaryExpr as cond_1 => {
                if cond_1.op == token::EQL {
                    let mutable elem: ast::Expr = nil
                    if is_slice_elem(cond_1.x) {
                        func_name = "Contains"
                        elem = cond_1.x
                        arg2 = cond_1.y
                    } else if is_slice_elem(cond_1.y) {
                        func_name = "Contains"
                        elem = cond_1.y
                        arg2 = cond_1.x
                    }
                    if elem != nil {
                        let t_elem = info.type_of(elem)
                        let t_needle = info.type_of(arg2)
                        if not types::identical(t_elem, t_needle) {
                            if not types::assignable_to(t_needle, t_elem) {
                                return
                            }
                            return
                        }
                    }
                }
            }
            &ast::CallExpr as cond_1 => {
                if cond_1.args.length() == 1 and is_slice_elem(cond_1.args[0]) and typeutil::callee(info, cond_1) != nil {
                    let (mutable sig, is_signature) = try_as<&types::Signature>(info.type_of(cond_1.fun))
                    if is_signature {
                        if sig.variadic() {
                            return
                        }
                        let t_elem = (assert_as<&types::Slice>(typeparams::core_type(info.type_of(rng.x)))).elem()
                        let t_param = sig.params().at(0).type()
                        if not types::identical(t_elem, t_param) {
                            return
                        }
                    }
                    func_name = "ContainsFunc"
                    arg2 = cond_1.fun
                }
            }
        }
        if func_name == "" {
            return
        }
        let body = if_stmt.body
        if body.list.length() == 0 {
            return
        }
        if not typesinternal::no_effects(info, arg2) {
            return
        }
        let uses_range_var = function(n: ast::Node) -> boolean {
            let (cur, ok) = cur_range.find_node(n)
            if not ok {
                panic(fmt::sprintf("FindNode(%T) failed", n))
            }
            return uses(index, cur, info.defs[assert_as<&ast::Ident>(rng.key)]) or (rng.value != nil and uses(index, cur, info.defs[assert_as<&ast::Ident>(rng.value)]))
        }
        if uses_range_var(body) {
            return
        }
        if uses_range_var(arg2) {
            return
        }
        let (prefix, import_edits) = refactor::add_import(info, file, "slices", "slices", func_name, rng.pos())
        let contains = fmt::sprintf("%s%s(%s, %s)", prefix, func_name, astutil::format(pass.fset, rng.x), astutil::format(pass.fset, arg2))
        let report = function(edits: [analysis::TextEdit]) {
            pass.report(analysis::Diagnostic {
                pos: rng.pos(),
                end: rng.end(),
                message: fmt::sprintf("Loop can be simplified using slices.%s", func_name),
                suggested_fixes: [analysis::SuggestedFix { message: "Replace loop by call to slices." + func_name, text_edits: edits.extend(import_edits) }],
            })
        }
        let (cur_body, _) = cur_range.find_node(body)
        let (cur_last_stmt, _) = cur_body.last_child()
        let mutable num_body_stmts = 0
        for cur_body_stmt in cur_body.children() {
            num_body_stmts += 1
            if cur_body_stmt != cur_last_stmt {
                for _ in cur_body_stmt.preorder(nil as &ast::BranchStmt, nil as &ast::ReturnStmt) {
                    return
                }
            }
        }
        when cur_last_stmt.node() is {
            &ast::ReturnStmt as last_stmt => {
                {
                    let (cur_next, ok) = cur_range.next_sibling()
                    if ok {
                        let next_stmt = assert_as<ast::Stmt>(cur_next.node())
                        let tval = is_return_true_or_false(info, last_stmt)
                        let fval = is_return_true_or_false(info, next_stmt)
                        if body.list.length() == 1 and tval * fval < 0 {
                            report([analysis::TextEdit { pos: rng.pos(), end: next_stmt.pos() }, analysis::TextEdit { pos: next_stmt.pos(), end: next_stmt.end(), new_text: fmt::appendf(nil, "return %s%s", cond(tval > 0, "", "!"), contains) }])
                            return
                        }
                    }
                }
                report([analysis::TextEdit { pos: rng.pos(), end: if_stmt.body.pos(), new_text: fmt::appendf(nil, "if %s ", contains) }, analysis::TextEdit { pos: if_stmt.body.end(), end: rng.end() }])
                return
            }
            &ast::BranchStmt as last_stmt => {
                if last_stmt.tok == token::BREAK and last_stmt.label == nil {
                    if num_body_stmts == 1 {
                        return
                    }
                    let mutable prev_stmt: ast::Stmt = nil
                    {
                        let (cur_prev, ok) = cur_range.prev_sibling()
                        if ok {
                            (prev_stmt, _) = try_as<ast::Stmt>(cur_prev.node())
                        }
                    }
                    {
                        let (assign, ok) = try_as<&ast::AssignStmt>(body.list[0])
                        if ok and body.list.length() == 2 and assign.tok == token::ASSIGN and assign.lhs.length() == 1 and assign.rhs.length() == 1 {
                            let assign_bool = is_true_or_false(info, assign.rhs[0])
                            {
                                let (prev_assign, ok) = try_as<&ast::AssignStmt>(prev_stmt)
                                if ok and prev_assign.lhs.length() == 1 and prev_assign.rhs.length() == 1 and assign_bool != 0 and astutil::equal_syntax(prev_assign.lhs[0], assign.lhs[0]) and assign_bool == -is_true_or_false(info, prev_assign.rhs[0]) {
                                    let neg = cond(assign_bool < 0, "!", "")
                                    report([analysis::TextEdit { pos: prev_assign.rhs[0].pos(), end: prev_assign.rhs[0].end(), new_text: (neg + contains) as [byte] }, analysis::TextEdit { pos: prev_assign.rhs[0].end(), end: rng.end() }])
                                    return
                                }
                            }
                        }
                    }
                    report([analysis::TextEdit { pos: rng.pos(), end: if_stmt.body.pos(), new_text: fmt::appendf(nil, "if %s ", contains) }, analysis::TextEdit { pos: function() -> token::Pos {
                        if body.list.length() > 1 {
                            let (before_break, _) = cur_last_stmt.prev_sibling()
                            return before_break.node().end()
                        }
                        return last_stmt.pos()
                    }(), end: last_stmt.end() }, analysis::TextEdit { pos: if_stmt.body.end(), end: rng.end() }])
                    return
                }
            }
        }
    }
    for cur_file in files_using_go_version(pass, versions::GO1_21) {
        let file = assert_as<&ast::File>(cur_file.node())
        for cur_range in cur_file.preorder(nil as &ast::RangeStmt) {
            let rng = assert_as<&ast::RangeStmt>(cur_range.node())
            if is<&ast::Ident>(rng.key) and rng.tok == token::DEFINE and rng.body.list.length() == 1 and is<&types::Slice>(typeparams::core_type(info.type_of(rng.x))) {
                {
                    let (if_stmt, ok) = try_as<&ast::IfStmt>(rng.body.list[0])
                    if ok and if_stmt.init == nil and if_stmt.else == nil {
                        check(file, cur_range)
                    }
                }
            }
        }
    }
    return (nil, nil)
}

// is_return_true_or_false returns nonzero if stmt returns true (+1) or false (-1).
function is_return_true_or_false(info: &types::Info, stmt: ast::Stmt) -> integer {
    {
        let (ret, ok) = try_as<&ast::ReturnStmt>(stmt)
        if ok and ret.results.length() == 1 {
            return is_true_or_false(info, ret.results[0])
        }
    }
    return 0
}

// is_true_or_false returns nonzero if expr is literally true (+1) or false (-1).
function is_true_or_false(info: &types::Info, expr: ast::Expr) -> integer {
    {
        let (id, ok) = try_as<&ast::Ident>(expr)
        if ok {
            when info.uses[id] is {
                builtin_true => {
                    return +1
                }
                builtin_false => {
                    return -1
                }
            }
        }
    }
    return 0
}
