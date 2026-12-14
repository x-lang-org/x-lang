// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/embedlit.go
module modernize

import bytes
import fmt
import go.ast
import go.token
import go.types
import slices
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let embed_lit_analyzer = &analysis::Analyzer {
    name: "embedlit",
    doc: analyzerutil::must_extract_doc(doc, "embedlit"),
    requires: [inspect::analyzer, typeindexanalyzer::analyzer],
    run: run_embed_lit,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#embedlit",
}

// Go1.27 introduced the ability to directly access embedded struct fields.
// The embedlit modernizer suggests two types of fixes that use this feature:
// 1. Removing redundant field type specifiers in embedded struct fields.
// 2. Moving embedded struct field assignments inside of the struct literal
// initialization.
function run_embed_lit(pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    for cur_lit in inspect.root().preorder(nil as &ast::CompositeLit) {
        if cur_lit.parent_edge_kind() != edge::KEY_VALUE_EXPR_VALUE {
            if not embedlit_unnest(pass, info, cur_lit) {
                let err = embedlit_combine(pass, index, info, cur_lit)
                if err != nil {
                    return (nil, err)
                }
            }
        }
    }
    return (nil, nil)
}

// Pattern A: removing unneeded embedded field type specifier from the struct
// literal.
// T{U: U{f: v, ...}} => T{f: v, ...}
// It returns true if it reported a diagnostic with edits.
function embedlit_unnest(mutable pass: &analysis::Pass, mutable info: &types::Info, cur_lit: inspector::Cursor) -> boolean {
    let mutable edits: [analysis::TextEdit] = nil
    let mutable names: [string] = nil
    let lit = assert_as<&ast::CompositeLit>(cur_lit.node())
    let comp_lit_type = info.type_of(lit)
    let mutable check_lit: (&ast::CompositeLit) -> unit = nil
    check_lit = function(lit: &ast::CompositeLit) {
        for (i, elt) in lit.elts {
            {
                let (mutable kv, ok) = try_as<&ast::KeyValueExpr>(elt)
                if ok {
                    {
                        let inner_lit = is_embedded_field_lit(info, comp_lit_type, kv)
                        if inner_lit != nil {
                            let closing_pos = inner_lit.elts[inner_lit.elts.length() - 1].end()
                            let file = astutil::enclosing_file(cur_lit)
                            if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_27) {
                                return
                            }
                            if not moreiters::empty(astutil::comments(file, kv.pos(), inner_lit.lbrace + 1)) or not moreiters::empty(astutil::comments(file, closing_pos, inner_lit.rbrace + 1)) {
                                continue
                            }
                            let mutable start_pos = kv.pos()
                            let mutable end_pos = inner_lit.lbrace + 1
                            let mutable tok_file = pass.fset.file(kv.pos())
                            let line_of = function(pos: token::Pos) -> integer {
                                return tok_file.position_for(pos, false).line
                            }
                            let cur_line = line_of(kv.pos())
                            let mutable prev_line: integer = 0
                            if i == 0 {
                                prev_line = line_of(lit.lbrace)
                            } else {
                                prev_line = line_of(lit.elts[i - 1].end())
                            }
                            if prev_line < cur_line and cur_line < tok_file.line_count() and line_of(inner_lit.elts[0].pos()) > cur_line {
                                let line_start = tok_file.line_start(cur_line)
                                let next_line_start = tok_file.line_start(cur_line + 1)
                                if moreiters::empty(astutil::comments(file, line_start, next_line_start)) {
                                    start_pos = tok_file.line_start(cur_line)
                                    end_pos = next_line_start
                                }
                            }
                            edits = edits.extend([analysis::TextEdit { pos: start_pos, end: end_pos }, analysis::TextEdit { pos: closing_pos, end: inner_lit.rbrace + 1 }])
                            names = names.appending((assert_as<&ast::Ident>(kv.key)).name)
                            check_lit(inner_lit)
                        }
                    }
                }
            }
        }
    }
    check_lit(lit)
    if edits.length() > 0 {
        pass.report(analysis::Diagnostic {
            pos: cur_lit.node().pos(),
            end: cur_lit.node().end(),
            message: "embedded field type can be removed from struct literal",
            suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Remove embedded field type%s %s", cond(names.length() == 1, "", "s"), strings::join(names, ", ")), text_edits: edits }],
        })
        return true
    }
    return false
}

// Pattern B: moving embedded field assignments inside the struct literal
// initialization.
// t := T{...}; t.x = x => t := T{..., x: x}
// (or var t = ...)
function embedlit_combine(mutable pass: &analysis::Pass, index: &typeindex::Index, mutable info: &types::Info, cur_lit: inspector::Cursor) -> Error {
    let comp_lit = assert_as<&ast::CompositeLit>(cur_lit.node())
    if not moreiters::every(slices::values(comp_lit.elts), function(e: ast::Expr) -> boolean {
        return is<&ast::KeyValueExpr>(e)
    }) {
        return nil
    }
    let mutable lhs: &ast::Ident = nil
    let mutable cur_stmt = inspector::Cursor {}
    when cur_lit.parent_edge_kind() is {
        edge::ASSIGN_STMT_RHS => {
            let assign = assert_as<&ast::AssignStmt>(cur_lit.parent().node())
            if assign.lhs.length() != 1 {
                return nil
            }
            {
                let (id, ok) = try_as<&ast::Ident>(assign.lhs[0])
                if ok {
                    lhs = id
                    cur_stmt = cur_lit.parent()
                }
            }
        }
        edge::VALUE_SPEC_VALUES => {
            let spec = assert_as<&ast::ValueSpec>(cur_lit.parent().node())
            if spec.names.length() != 1 {
                return nil
            }
            lhs = spec.names[0]
            {
                let (decl, ok) = moreiters::first(cur_lit.enclosing(nil as &ast::DeclStmt))
                if ok {
                    {
                        let (gdecl, ok) = try_as<&ast::GenDecl>((assert_as<&ast::DeclStmt>(decl.node())).decl)
                        if ok and gdecl.specs.length() == 1 {
                            cur_stmt = decl
                        }
                    }
                }
            }
        }
        _ => {
            return nil
        }
    }
    if lhs == nil or not cur_stmt.valid() {
        return nil
    }
    let comp_lit_type = info.type_of(comp_lit)
    let t_obj = info.object_of(lhs)
    let mutable first_stmt = inspector::Cursor {}
    let mutable last_stmt = inspector::Cursor {}
    let mutable has_embedded_selection: boolean = false
    if comp_lit_type == nil {
        return nil
    }
    let mutable field_paths: [[integer]] = nil
    for elt in comp_lit.elts {
        let (k, ok) = try_as<&ast::Ident>((assert_as<&ast::KeyValueExpr>(elt)).key)
        if not ok {
            return nil
        }
        let (_, idx, _) = types::lookup_field_or_method(comp_lit_type, true, pass.pkg, k.name)
        if idx.length() == 0 {
            return nil
        }
        field_paths = field_paths.appending(idx)
    }
    label 'stmtloop:
    loop {
        let mutable ok: boolean = false
        (cur_stmt, ok) = cur_stmt.next_sibling()
        if not ok {
            break
        }
        let mutable assign: &ast::AssignStmt = nil
        (assign, ok) = try_as<&ast::AssignStmt>(cur_stmt.node())
        if not ok or assign.lhs.length() != 1 or not (assign.tok == token::ASSIGN or assign.tok == token::DEFINE) {
            break
        }
        let expr = assign.lhs[0]
        let mutable sel: &ast::SelectorExpr = nil
        (sel, ok) = try_as<&ast::SelectorExpr>(expr)
        if not ok {
            break
        }
        let mutable sel_x_id: &ast::Ident = nil
        (sel_x_id, ok) = try_as<&ast::Ident>(sel.x)
        if not ok {
            break
        }
        let obj = info.object_of(sel_x_id)
        if obj != t_obj {
            break
        }
        let (field_obj, assign_idx, indirect) = types::lookup_field_or_method(comp_lit_type, true, pass.pkg, sel.sel.name)
        let mutable field_var: &types::Var = nil
        (field_var, ok) = try_as<&types::Var>(field_obj)
        if not ok or assign_idx.length() == 0 or indirect {
            break
        }
        if slices::contains_func(field_paths, function(index: [integer]) -> boolean {
            return path_conflicts(index, assign_idx)
        }) {
            break
        }
        if field_var.embedded() or assign_idx.length() > 1 {
            has_embedded_selection = true
        }
        let rhs_cur = cur_stmt.child_at(edge::ASSIGN_STMT_RHS, 0)
        if uses(index, rhs_cur, t_obj) {
            break
        }
        for c in rhs_cur.preorder(nil as &ast::Ident) {
            let id = assert_as<&ast::Ident>(c.node())
            if info.object_of(id) == t_obj {
                break 'stmtloop
            }
        }
        field_paths = field_paths.appending(assign_idx)
        if not first_stmt.valid() {
            first_stmt = cur_stmt
        }
        last_stmt = cur_stmt
    }
    if not first_stmt.valid() or not has_embedded_selection {
        return nil
    }
    let file = astutil::enclosing_file(cur_lit)
    if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_27) {
        return nil
    }
    let mutable tok_file = pass.fset.file(comp_lit.rbrace)
    let filename = tok_file.name()
    let (src, err) = pass.read_file(filename)
    if err != nil {
        return err
    }
    let mutable has_trailing_comma = false
    if comp_lit.elts.length() > 0 {
        let last_elt = comp_lit.elts[comp_lit.elts.length() - 1]
        let last_elt_offset = tok_file.offset(last_elt.end())
        let rbrace_offset = tok_file.offset(comp_lit.rbrace)
        let span = bytes::clone(src[last_elt_offset..<rbrace_offset])
        for co in astutil::comments(file, last_elt.end(), comp_lit.rbrace) {
            let start = max(tok_file.offset(co.pos()) - last_elt_offset, 0)
            let end = min(tok_file.offset(co.end()) - last_elt_offset, span.length())
            if start < end {
                span[start..<end].clear()
            }
        }
        has_trailing_comma = bytes::contains(span, "," as [byte])
    }
    let mutable edits: [analysis::TextEdit] = nil
    if comp_lit.elts.length() > 0 and not has_trailing_comma {
        edits = edits.appending(analysis::TextEdit { pos: comp_lit.rbrace, end: comp_lit.rbrace + 1, new_text: "," as [byte] })
    } else {
        edits = edits.appending(analysis::TextEdit { pos: comp_lit.rbrace, end: comp_lit.rbrace + 1 })
    }
    cur_stmt = first_stmt
    let mutable prev_stmt = inspector::Cursor {}
    loop {
        let mutable assign = assert_as<&ast::AssignStmt>(cur_stmt.node())
        let expr = assign.lhs[0]
        let mutable sel = assert_as<&ast::SelectorExpr>(expr)
        edits = edits.appending(analysis::TextEdit { pos: assign.pos(), end: sel.sel.pos() })
        edits = edits.appending(analysis::TextEdit { pos: expr.end(), end: assign.tok_pos + 1, new_text: ":" as [byte] })
        if prev_stmt.valid() {
            edits = edits.appending(analysis::TextEdit { pos: prev_stmt.node().end(), new_text: "," as [byte] })
        }
        if cur_stmt == last_stmt {
            edits = edits.appending(analysis::TextEdit { pos: assign.end(), new_text: "}" as [byte] })
            break
        }
        prev_stmt = cur_stmt
        (cur_stmt, _) = cur_stmt.next_sibling()
    }
    pass.report(analysis::Diagnostic {
        pos: cur_lit.node().pos(),
        end: cur_lit.node().end(),
        message: "embedded field assignment can be moved to struct literal",
        suggested_fixes: [analysis::SuggestedFix { message: "Move embedded field assignment to struct literal", text_edits: edits }],
    })
    return nil
}

// is_embedded_field_lit determines whether elt is a KeyValueExpr "T: T{...}" for
// an embedded field for which we can safely remove its type.
// If so, it returns the corresponding CompositeLit.
// If elt contains an unkeyed field or ambiguous type, it returns nil.
function is_embedded_field_lit(info: &types::Info, top_level_type: types::Type, kv: &ast::KeyValueExpr) -> &ast::CompositeLit {
    let mutable obj = keyed_field(info, kv)
    if obj == nil or not obj.embedded() {
        return nil
    }
    let (lit, ok) = try_as<&ast::CompositeLit>(kv.value)
    if not ok or lit.elts.length() == 0 {
        return nil
    }
    for elt in lit.elts {
        let (kv, ok) = try_as<&ast::KeyValueExpr>(elt)
        if not ok {
            return nil
        }
        let mutable obj = keyed_field(info, kv)
        if obj == nil {
            return nil
        }
        let k = assert_as<&ast::Ident>(kv.key)
        let (parent_obj, _, _) = types::lookup_field_or_method(top_level_type, true, obj.object.pkg(), k.name)
        if parent_obj != obj {
            return nil
        }
    }
    return lit
}

// keyed_field reports whether the key of kv is an embedded field type. If so, it
// returns the type of the embedded field, otherwise it returns nil.
function keyed_field(mutable info: &types::Info, kv: &ast::KeyValueExpr) -> &types::Var {
    let (k, mutable ok) = try_as<&ast::Ident>(kv.key)
    if not ok {
        return nil
    }
    let mutable obj: &types::Var = nil
    (obj, ok) = try_as<&types::Var>(info.object_of(k))
    if not ok or not obj.is_field() {
        return nil
    }
    return obj
}

// path_conflicts reports whether the specified index paths conflict.
// Two index paths conflict if one is a prefix of the other.
function path_conflicts(p1: [integer], p2: [integer]) -> boolean {
    return (p1.length() >= p2.length() and slices::equal(p1[..<p2.length()], p2)) or (p2.length() >= p1.length() and slices::equal(p2[..<p1.length()], p1))
}
