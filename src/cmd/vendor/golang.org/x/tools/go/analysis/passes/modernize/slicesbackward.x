// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/slicesbackward.go
module modernize

import fmt
import go.ast
import go.token
import go.types
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/goplsexport"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

let slices_backward_analyzer = &analysis::Analyzer {
    name: "slicesbackward",
    doc: analyzerutil::must_extract_doc(doc, "slicesbackward"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: slicesbackward,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#slicesbackward",
}

function init() {
    goplsexport::slices_backward_modernizer = slices_backward_analyzer
}

// slicesbackward offers a fix to replace a manually-written backward loop:
// for i := s.length() - 1; i >= 0; i-- {
// use(s[i])
// }
// with a range loop using slices.Backward (added in Go 1.23):
// for _, v := range slices.Backward(s) {
// use(v)
// }
// If the loop index is needed beyond just indexing into the slice, both
// the index and value variables are kept:
// for i, v := range slices.Backward(s) { ... }
function slicesbackward(pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "slices") {
        return (nil, nil)
    }
    let mutable info = pass.types_info
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    for cur_file in files_using_go_version(pass, versions::GO1_23) {
        let file = assert_as<&ast::File>(cur_file.node())
        label 'next_loop:
        for cur_loop in cur_file.preorder(nil as &ast::ForStmt) {
            let mutable loop_count = assert_as<&ast::ForStmt>(cur_loop.node())
            let (init, mutable ok) = try_as<&ast::AssignStmt>(loop_count.init)
            if not ok or not is_simple_assign(init) {
                continue
            }
            let mutable index_ident: &ast::Ident = nil
            (index_ident, ok) = try_as<&ast::Ident>(init.lhs[0])
            if not ok {
                continue
            }
            let index_obj = assert_as<&types::Var>(info.object_of(index_ident))
            let mutable bin_rhs: &ast::BinaryExpr = nil
            (bin_rhs, ok) = try_as<&ast::BinaryExpr>(init.rhs[0])
            if not ok or bin_rhs.op != token::SUB {
                continue
            }
            if not is_int_literal(info, bin_rhs.y, 1) {
                continue
            }
            let mutable len_call: &ast::CallExpr = nil
            (len_call, ok) = try_as<&ast::CallExpr>(bin_rhs.x)
            if not ok or typeutil::callee(info, len_call) != builtin_len {
                continue
            }
            if len_call.args.length() != 1 {
                continue
            }
            let slice_expr = len_call.args[0]
            {
                let (_, ok) = try_as<&types::Slice>(info.type_of(slice_expr).underlying())
                if not ok {
                    continue
                }
            }
            let mutable cond: &ast::BinaryExpr = nil
            (cond, ok) = try_as<&ast::BinaryExpr>(loop_count.cond)
            if not ok or cond.op != token::GEQ {
                continue
            }
            if not astutil::equal_syntax(cond.x, index_ident) {
                continue
            }
            if not is_zero_int_const(info, cond.y) {
                continue
            }
            let mutable dec: &ast::IncDecStmt = nil
            (dec, ok) = try_as<&ast::IncDecStmt>(loop_count.post)
            if not ok or dec.tok != token::DEC {
                continue
            }
            if not astutil::equal_syntax(dec.x, index_ident) {
                continue
            }
            let body_cur = cur_loop.child(loop_count.body)
            for cur_use in index.uses(index_obj) {
                if not typesinternal::is_assigned_or_address_taken(info, cur_use) {
                    continue
                }
                if body_cur.contains(cur_use) {
                    continue 'next_loop
                }
                if init.tok == token::ASSIGN and not cur_loop.contains(cur_use) {
                    continue 'next_loop
                }
            }
            let mutable first_slice_idx_assign: &ast::AssignStmt = nil
            let mutable slice_idxs_replace: [&ast::IndexExpr] = nil
            let mutable slice_idxs: integer = 0
            let mutable other_uses: integer = 0
            for cur_use in index.uses(index_obj) {
                if not body_cur.contains(cur_use) {
                    continue
                }
                if cur_use.parent_edge_kind() == edge::INDEX_EXPR_INDEX {
                    let cur_idx = cur_use.parent()
                    if typesinternal::is_assigned_or_address_taken(info, cur_idx) {
                        continue 'next_loop
                    }
                    let idx_expr = assert_as<&ast::IndexExpr>(cur_idx.node())
                    if astutil::equal_syntax(idx_expr.x, slice_expr) {
                        slice_idxs += 1
                        if first_slice_idx_assign == nil and cur_idx.parent_edge_kind() == edge::ASSIGN_STMT_RHS {
                            let assign_stmt = assert_as<&ast::AssignStmt>(cur_idx.parent().node())
                            if assign_stmt.lhs.length() == 1 and assign_stmt.tok == token::DEFINE {
                                first_slice_idx_assign = assign_stmt
                                continue
                            }
                        }
                        slice_idxs_replace = slice_idxs_replace.appending(idx_expr)
                        continue
                    }
                }
                other_uses += 1
            }
            let slice_str = astutil::format(pass.fset, slice_expr)
            let (prefix, mutable edits) = refactor::add_import(info, file, "slices", "slices", "Backward", loop_count.pos())
            let mutable elem_name = choose_value_name(first_slice_idx_assign, slice_str)
            elem_name = fresh_name(info, index, info.scopes[loop_count], loop_count.pos(), body_cur, body_cur, token::NO_POS, elem_name)
            for sx in slice_idxs_replace {
                edits = edits.appending(analysis::TextEdit { pos: sx.pos(), end: sx.end(), new_text: elem_name as [byte] })
            }
            if first_slice_idx_assign != nil {
                edits = edits.appending(analysis::TextEdit { pos: first_slice_idx_assign.pos(), end: first_slice_idx_assign.end() })
            }
            let mutable vars: string = ""
            if other_uses == 0 {
                vars = fmt::sprintf("_, %s", elem_name)
            } else if slice_idxs == 0 {
                vars = index_ident.name
            } else {
                vars = fmt::sprintf("%s, %s", index_ident.name, elem_name)
            }
            let header = fmt::sprintf("%s := range %sBackward(%s)", vars, prefix, slice_str)
            edits = edits.appending(analysis::TextEdit { pos: loop_count.init.pos(), end: loop_count.post.end(), new_text: header as [byte] })
            pass.report(analysis::Diagnostic {
                pos: loop_count.init.pos(),
                end: loop_count.post.end(),
                message: "backward loop over slice can be modernized using slices.Backward",
                suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace with range slices.Backward(%s)", slice_str), text_edits: edits }],
            })
        }
    }
    return (nil, nil)
}

// choose_value_name uses a heuristic to generate a name for the value variable in
// the call to slices.Backward.
function choose_value_name(assign: &ast::AssignStmt, slice_str: string) -> string {
    if assign != nil {
        return (assert_as<&ast::Ident>(assign.lhs[0])).name
    }
    if token::is_identifier(slice_str) and slice_str.length() > 1 {
        {
            let (single, ok) = strings::cut_suffix(slice_str, "s")
            if ok {
                return single
            }
        }
        return slice_str[..<1]
    }
    return "v"
}
