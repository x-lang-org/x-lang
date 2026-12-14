// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/stringsbuilder.go
module modernize

import cmp
import fmt
import go.ast
import go.constant
import go.token
import go.types
import maps
import slices
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal/typeindex"

export let strings_builder_analyzer = &analysis::Analyzer {
    name: "stringsbuilder",
    doc: analyzerutil::must_extract_doc(doc, "stringsbuilder"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: stringsbuilder,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#stringbuilder",
}

// stringsbuilder replaces string += string in a loop by strings.Builder.
function stringsbuilder(mutable pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "strings", "runtime") {
        return (nil, nil)
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    let mutable candidates = ({&types::Var: boolean})::new()
    for cur_assign in inspect.root().preorder(nil as &ast::AssignStmt) {
        let assign = assert_as<&ast::AssignStmt>(cur_assign.node())
        if assign.tok == token::ADD_ASSIGN and is<&ast::Ident>(assign.lhs[0]) {
            {
                let (mutable v, ok) = try_as<&types::Var>(info.uses[assert_as<&ast::Ident>(assign.lhs[0])])
                if ok and v.kind() == types::LOCAL_VAR and types::identical(v.object.type(), builtin_string.type()) {
                    candidates[v] = true
                }
            }
        }
    }
    let lexical_order = function(mutable x: &types::Var, mutable y: &types::Var) -> integer {
        return cmp::compare(x.object.pos(), y.object.pos())
    }
    let mutable last_edit_file: &ast::File = nil
    let mutable last_edit_end: token::Pos = 0
    label 'nextcand:
    for v in slices::sorted_func(maps::keys(candidates), lexical_order) {
        let mutable edits: [analysis::TextEdit] = nil
        let mutable post_edits: [analysis::TextEdit] = nil
        let (def, ok) = index.def(v)
        if not ok {
            continue
        }
        let file = astutil::enclosing_file(def)
        if file == last_edit_file and v.object.pos() < last_edit_end {
            continue
        }
        let filename = pass.fset.file(file.file_start).name()
        if strings::has_suffix(filename, "_test.go") {
            continue
        }
        let ek = def.parent_edge_kind()
        if ek == edge::ASSIGN_STMT_LHS and (assert_as<&ast::AssignStmt>(def.parent().node())).lhs.length() == 1 {
            let mutable assign = assert_as<&ast::AssignStmt>(def.parent().node())
            when def.parent().parent().node() is {
                &ast::BlockStmt | &ast::CaseClause | &ast::CommClause => {
                }
                _ => {
                    continue
                }
            }
            let (prefix, import_edits) = refactor::add_import(info, astutil::enclosing_file(def), "strings", "strings", "Builder", v.object.pos())
            edits = edits.extend(import_edits)
            if is_empty_string(info, assign.rhs[0]) {
                edits = edits.appending(analysis::TextEdit { pos: assign.pos(), end: assign.end(), new_text: fmt::appendf(nil, "var %[1]s %[2]sBuilder", v.object.name(), prefix) })
            } else {
                edits = edits.extend([analysis::TextEdit { pos: assign.pos(), end: assign.rhs[0].pos(), new_text: fmt::appendf(nil, "var %[1]s %[2]sBuilder; %[1]s.WriteString(", v.object.name(), prefix) }, analysis::TextEdit { pos: assign.end(), end: assign.end(), new_text: ")" as [byte] }])
            }
        } else if ek == edge::VALUE_SPEC_NAMES and (assert_as<&ast::ValueSpec>(def.parent().node())).names.length() == 1 and first(def.parent().parent().last_child()) == def.parent() {
            let (prefix, import_edits) = refactor::add_import(info, astutil::enclosing_file(def), "strings", "strings", "Builder", v.object.pos())
            edits = edits.extend(import_edits)
            let mutable spec = assert_as<&ast::ValueSpec>(def.parent().node())
            let mutable decl = assert_as<&ast::GenDecl>(def.parent().parent().node())
            let mutable init = spec.names[0].end()
            if spec.type != nil {
                init = spec.type.end()
            }
            edits = edits.appending(analysis::TextEdit { pos: spec.names[0].end(), end: init, new_text: fmt::appendf(nil, " %sBuilder", prefix) })
            if spec.values.length() > 0 and not is_empty_string(info, spec.values[0]) {
                if decl.rparen.is_valid() {
                    edits = edits.extend([analysis::TextEdit { pos: init, end: init, new_text: ")" as [byte] }, analysis::TextEdit { pos: spec.values[0].end(), end: decl.end() }])
                }
                edits = edits.extend([analysis::TextEdit { pos: init, end: spec.values[0].pos(), new_text: fmt::appendf(nil, "; %s.WriteString(", v.object.name()) }, analysis::TextEdit { pos: spec.values[0].end(), end: spec.values[0].end(), new_text: ")" as [byte] }])
            } else {
                edits = edits.appending(analysis::TextEdit { pos: init, end: spec.end() })
            }
        } else {
            continue
        }
        let mutable num_loop_assigns: integer = 0
        let mutable loop_assign: &ast::AssignStmt = nil
        let mutable seen_rvalue_use: boolean = false
        for cur_use in index.uses(v) {
            cur_use = astutil::unparen_enclosing_cursor(cur_use)
            let ek = cur_use.parent_edge_kind()
            let intervening = function(types: [ast::Node]...) -> boolean {
                for cur in cur_use.enclosing(types...) {
                    if v.object.pos() <= cur.node().pos() {
                        return true
                    }
                }
                return false
            }
            if ek == edge::ASSIGN_STMT_LHS {
                if seen_rvalue_use {
                    continue 'nextcand
                }
                let mutable assign = assert_as<&ast::AssignStmt>(cur_use.parent().node())
                if assign.tok != token::ADD_ASSIGN {
                    continue 'nextcand
                }
                if intervening(nil as &ast::ForStmt, nil as &ast::RangeStmt) {
                    num_loop_assigns += 1
                    if loop_assign == nil {
                        loop_assign = assign
                    }
                }
                edits = edits.appending(analysis::TextEdit { pos: assign.lhs[0].end(), end: assign.rhs[0].pos(), new_text: ".WriteString(" as [byte] })
                post_edits = post_edits.appending(analysis::TextEdit { pos: assign.end(), end: assign.end(), new_text: ")" as [byte] })
            } else if ek == edge::UNARY_EXPR_X and (assert_as<&ast::UnaryExpr>(cur_use.parent().node())).op == token::AND {
                continue 'nextcand
            } else {
                seen_rvalue_use = true
                edits = edits.appending(analysis::TextEdit { pos: cur_use.node().end(), end: cur_use.node().end(), new_text: ".String()" as [byte] })
            }
        }
        if not seen_rvalue_use {
            continue 'nextcand
        }
        if num_loop_assigns == 0 {
            continue 'nextcand
        }
        edits = edits.extend(post_edits)
        last_edit_file = file
        last_edit_end = edits[edits.length() - 1].end
        pass.report(analysis::Diagnostic {
            pos: loop_assign.pos(),
            end: loop_assign.end(),
            message: "using string += string in a loop is inefficient",
            suggested_fixes: [analysis::SuggestedFix { message: "Replace string += string with strings.Builder", text_edits: edits }],
        })
    }
    return (nil, nil)
}

// is_empty_string reports whether e (a string-typed expression) has constant value "".
function is_empty_string(info: &types::Info, e: ast::Expr) -> boolean {
    let (tv, ok) = info.types[e]
    return ok and tv.value != nil and constant::string_val(tv.value) == ""
}
