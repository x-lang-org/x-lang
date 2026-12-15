// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/stringscutprefix.x
module modernize

import fmt
import go.ast
import go.token
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let strings_cut_prefix_analyzer = &analysis::Analyzer {
    name: "stringscutprefix",
    doc: analyzerutil::must_extract_doc(doc, "stringscutprefix"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: stringscutprefix,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#stringscutprefix",
}

// stringscutprefix offers a fix to replace an if statement which
// calls to the 2 patterns below with strings.CutPrefix or strings.CutSuffix.
// Patterns:
// 1. if strings.HasPrefix(s, pre) { use(strings.TrimPrefix(s, pre) }
// =>
// if after, ok := strings.CutPrefix(s, pre); ok { use(after) }
// 2. if after := strings.TrimPrefix(s, pre); after != s { use(after) }
// =>
// if after, ok := strings.CutPrefix(s, pre); ok { use(after) }
// Similar patterns apply for CutSuffix.
// The use must occur within the first statement of the block, and the offered fix
// only replaces the first occurrence of strings.TrimPrefix/TrimSuffix.
// Variants:
// - bytes.HasPrefix/HasSuffix usage as pattern 1.
function stringscutprefix(pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let mutable info = pass.types_info
    let strings_trim_prefix = index.object("strings", "TrimPrefix")
    let bytes_trim_prefix = index.object("bytes", "TrimPrefix")
    let strings_trim_suffix = index.object("strings", "TrimSuffix")
    let bytes_trim_suffix = index.object("bytes", "TrimSuffix")
    if not index.used(strings_trim_prefix, bytes_trim_prefix, strings_trim_suffix, bytes_trim_suffix) {
        return (nil, nil)
    }
    for cur_file in files_using_go_version(pass, versions::GO1_20) {
        for cur_if_stmt in cur_file.preorder(nil as &ast::IfStmt) {
            let mutable if_stmt = assert_as<&ast::IfStmt>(cur_if_stmt.node())
            {
                let (mutable call, ok) = try_as<&ast::CallExpr>(if_stmt.cond)
                if ok and if_stmt.init == nil and if_stmt.body.list.length() > 0 {
                    let obj = typeutil::callee(info, call)
                    if not typesinternal::is_function_named(obj, "strings", "HasPrefix", "HasSuffix") and not typesinternal::is_function_named(obj, "bytes", "HasPrefix", "HasSuffix") {
                        continue
                    }
                    let is_prefix = strings::has_suffix(obj.name(), "Prefix")
                    let first_stmt = cur_if_stmt.child(if_stmt.body).child(if_stmt.body.list[0])
                    for cur_call in first_stmt.preorder(nil as &ast::CallExpr) {
                        let mutable call1 = assert_as<&ast::CallExpr>(cur_call.node())
                        let obj1 = typeutil::callee(info, call1)
                        if obj1 == nil or (obj1 != strings_trim_prefix and obj1 != bytes_trim_prefix and obj1 != strings_trim_suffix and obj1 != bytes_trim_suffix) {
                            continue
                        }
                        let is_prefix1 = strings::has_suffix(obj1.name(), "Prefix")
                        let mutable cut_func_name: string = ""
                        let mutable var_name: string = ""
                        let mutable message: string = ""
                        let mutable fix_message: string = ""
                        if is_prefix and is_prefix1 {
                            cut_func_name = "CutPrefix"
                            var_name = "after"
                            message = "HasPrefix + TrimPrefix can be simplified to CutPrefix"
                            fix_message = "Replace HasPrefix/TrimPrefix with CutPrefix"
                        } else if not is_prefix and not is_prefix1 {
                            cut_func_name = "CutSuffix"
                            var_name = "before"
                            message = "HasSuffix + TrimSuffix can be simplified to CutSuffix"
                            fix_message = "Replace HasSuffix/TrimSuffix with CutSuffix"
                        } else {
                            continue
                        }
                        let s0 = call.args[0]
                        let pre0 = call.args[1]
                        let s = call1.args[0]
                        let pre = call1.args[1]
                        if astutil::equal_syntax(s0, s) and astutil::equal_syntax(pre0, pre) {
                            let after = refactor::fresh_name(info.scopes[if_stmt], if_stmt.pos(), var_name)
                            let (prefix, import_edits) = refactor::add_import(info, assert_as<&ast::File>(cur_file.node()), obj1.pkg().name(), obj1.pkg().path(), cut_func_name, call.pos())
                            let ok_var_name = refactor::fresh_name(info.scopes[if_stmt], if_stmt.pos(), "ok")
                            pass.report(analysis::Diagnostic {
                                pos: call.pos(),
                                end: call.end(),
                                message: message,
                                suggested_fixes: [analysis::SuggestedFix { message: fix_message, text_edits: import_edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: call.fun.pos(), end: call.fun.pos(), new_text: fmt::appendf(nil, "%s, %s :=", after, ok_var_name) }, analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: fmt::appendf(nil, "%s%s", prefix, cut_func_name) }, analysis::TextEdit { pos: call.end(), end: call.end(), new_text: fmt::appendf(nil, "; %s ", ok_var_name) }, analysis::TextEdit { pos: call1.pos(), end: call1.end(), new_text: after as [byte] } }) }],
                            })
                            break
                        }
                    }
                }
            }
            {
                let (bin, ok) = try_as<&ast::BinaryExpr>(if_stmt.cond)
                if ok and bin.op == token::NEQ and if_stmt.init != nil and is_simple_assign(if_stmt.init) {
                    let assign = assert_as<&ast::AssignStmt>(if_stmt.init)
                    {
                        let (mutable call, ok) = try_as<&ast::CallExpr>(assign.rhs[0])
                        if ok and assign.tok == token::DEFINE {
                            let lhs = assign.lhs[0]
                            let obj = typeutil::callee(info, call)
                            if obj == nil or (obj != strings_trim_prefix and obj != bytes_trim_prefix and obj != strings_trim_suffix and obj != bytes_trim_suffix) {
                                continue
                            }
                            let is_prefix1 = strings::has_suffix(obj.name(), "Prefix")
                            let mutable cut_func_name: string = ""
                            let mutable message: string = ""
                            let mutable fix_message: string = ""
                            if is_prefix1 {
                                cut_func_name = "CutPrefix"
                                message = "TrimPrefix can be simplified to CutPrefix"
                                fix_message = "Replace TrimPrefix with CutPrefix"
                            } else {
                                cut_func_name = "CutSuffix"
                                message = "TrimSuffix can be simplified to CutSuffix"
                                fix_message = "Replace TrimSuffix with CutSuffix"
                            }
                            if (astutil::equal_syntax(lhs, bin.x) and astutil::equal_syntax(call.args[0], bin.y)) or (astutil::equal_syntax(lhs, bin.y) and astutil::equal_syntax(call.args[0], bin.x)) {
                                let ok_var_name = fresh_name(info, index, info.scopes[if_stmt], if_stmt.pos(), cur_if_stmt, cur_if_stmt, token::NO_POS, "ok")
                                let (prefix, import_edits) = refactor::add_import(info, assert_as<&ast::File>(cur_file.node()), obj.pkg().name(), obj.pkg().path(), cut_func_name, call.pos())
                                let mutable edits = import_edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: assign.lhs[0].end(), end: assign.lhs[0].end(), new_text: fmt::appendf(nil, ", %s", ok_var_name) }, analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: fmt::appendf(nil, "%s%s", prefix, cut_func_name) }, analysis::TextEdit { pos: if_stmt.cond.pos(), end: if_stmt.cond.end(), new_text: ok_var_name as [byte] } })
                                {
                                    let (id, ok) = try_as<&ast::Ident>(lhs)
                                    if ok {
                                        {
                                            let obj = info.object_of(id)
                                            if obj != nil and moreiters::len(index.uses(obj)) < 2 {
                                                edits = edits.appending(analysis::TextEdit { pos: assign.lhs[0].pos(), end: assign.lhs[0].end(), new_text: "_" as [byte] })
                                            }
                                        }
                                    }
                                }
                                pass.report(analysis::Diagnostic {
                                    pos: if_stmt.init.pos(),
                                    end: if_stmt.cond.end(),
                                    message: message,
                                    suggested_fixes: [analysis::SuggestedFix { message: fix_message, text_edits: edits }],
                                })
                            }
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}
