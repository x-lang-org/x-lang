// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/errorsastype.go
module modernize

import go.ast
import go.token
import go.types
import fmt
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/analysis/typeindex" as typeindexanalyzer
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/moreiters"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/typesinternal/typeindex"
import "golang.org/x/tools/internal/versions"

export let errors_as_type_analyzer = &analysis::Analyzer {
    name: "errorsastype",
    doc: analyzerutil::must_extract_doc(doc, "errorsastype"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#errorsastype",
    requires: [typeindexanalyzer::analyzer],
    run: errorsastype,
}

// errorsastype offers a fix to replace errors.As with the newer
// errors.AsType[T] following this pattern:
// var myerr *MyErr
// if errors.As(err, &myerr) { ... }
// =>
// if myerr, ok := errors.AsType[*MyErr](err); ok  { ... }
// (In principle several of these can then be chained using if/else,
// but we don't attempt that.)
// We offer the fix only within an if statement, but not within a
// switch case such as:
// var myerr *MyErr
// switch {
// case errors.As(err, &myerr):
// }
// because the transformation in that case would be ungainly.
// For the negated case (!errors.As), we use !ok instead.
// Note that the cmd/vet suite includes the "errorsas" analyzer, which
// detects actual mistakes in the use of errors.As. This logic does
// not belong in errorsas because the problems it fixes are merely
// stylistic.
// TODO(adonovan): support more cases:
// - if myerr := new(E); errors.As(err, myerr); { ... }
// - if errors.As(err, myerr) && othercond { ... }
function errorsastype(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable index = assert_as<&typeindex::Index>(pass.result_of[typeindexanalyzer::analyzer])
    let info = pass.types_info
    for cur_call in index.calls(index.object("errors", "As")) {
        let mutable call = assert_as<&ast::CallExpr>(cur_call.node())
        if call.args.length() < 2 {
            continue
        }
        let (mutable v, cur_decl_stmt, cur_if_stmt) = can_use_errors_as_type(info, index, cur_call)
        if v == nil {
            continue
        }
        let file = astutil::enclosing_file(cur_decl_stmt)
        if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_26) {
            continue
        }
        let mutable as_ident: &ast::Ident = nil
        when ast::unparen(call.fun) is {
            &ast::Ident as n => {
                as_ident = n
            }
            &ast::SelectorExpr as n => {
                as_ident = n.sel
            }
            _ => {
                panic("no Ident for errors.As")
            }
        }
        let qual = typesinternal::file_qualifier(file, pass.pkg)
        let errtype = types::type_string(v.object.type(), qual)
        let if_scope = info.scopes[assert_as<&ast::IfStmt>(cur_if_stmt.node())]
        let negated = cur_call.parent_edge_kind() == edge::UNARY_EXPR_X
        let ok_name = fresh_name(info, index, if_scope, v.object.pos(), cur_call, cur_if_stmt, token::NO_POS, "ok")
        let uses_v = moreiters::len(index.uses(v)) > 1
        let mutable edits = refactor::delete_stmt(pass.fset.file(call.fun.pos()), cur_decl_stmt).appending_all([analysis::TextEdit { pos: call.pos(), end: call.pos(), new_text: fmt::appendf(nil, "%s, %s := ", cond(uses_v, v.object.name(), "_"), ok_name) }, analysis::TextEdit { pos: as_ident.pos(), end: as_ident.end(), new_text: fmt::appendf(nil, "AsType[%s]", errtype) }, analysis::TextEdit { pos: call.args[0].end(), end: call.args[1].end() }, analysis::TextEdit { pos: call.end(), end: call.end(), new_text: fmt::appendf(nil, "; %s%s", cond(negated, "!", ""), ok_name) }])
        if negated {
            let unary_expr = assert_as<&ast::UnaryExpr>(cur_call.parent().node())
            edits = edits.appending(analysis::TextEdit { pos: unary_expr.op_pos, end: unary_expr.x.pos() })
        }
        pass.report(analysis::Diagnostic {
            pos: call.fun.pos(),
            end: call.fun.end(),
            message: fmt::sprintf("errors.As can be simplified using AsType[%s]", errtype),
            suggested_fixes: [analysis::SuggestedFix { message: fmt::sprintf("Replace errors.As with AsType[%s]", errtype), text_edits: edits }],
        })
    }
    return (nil, nil)
}

// can_use_errors_as_type reports whether curCall is a call to errors.As beneath an
// if statement, preceded by a declaration of the typed error var. The var must
// not be used outside the if statement.
// If the conditions are met, it returns the error var, the cursor for its
// DeclStmt, and the cursor for the IfStmt that contains the call to errors.As.
// Otherwise it returns a nil error var.
function can_use_errors_as_type(info: &types::Info, mutable index: &typeindex::Index, cur_call: inspector::Cursor) -> (&types::Var, inspector::Cursor, inspector::Cursor) {
    let cur_decl_stmt = inspector::Cursor {}
    let mutable cur_if_stmt = inspector::Cursor {}
    let mutable cur_cond = cur_call
    if cur_cond.parent_edge_kind() == edge::UNARY_EXPR_X {
        cur_cond = cur_cond.parent()
    }
    if cur_cond.parent_edge_kind() != edge::IF_STMT_COND {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    cur_if_stmt = cur_cond.parent()
    let if_stmt = assert_as<&ast::IfStmt>(cur_if_stmt.node())
    if if_stmt.init != nil {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    let (unary, mutable ok) = try_as<&ast::UnaryExpr>((assert_as<&ast::CallExpr>(cur_call.node())).args[1])
    if not ok or unary.op != token::AND {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    let mutable id: &ast::Ident = nil
    (id, ok) = try_as<&ast::Ident>(unary.x)
    if not ok {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    let mutable v = assert_as<&types::Var>(info.uses[id])
    let mutable cur_def = inspector::Cursor {}
    (cur_def, ok) = index.def(v)
    if not ok {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    for cur_use in index.uses(v) {
        if not cur_if_stmt.contains(cur_use) {
            return (nil, cur_decl_stmt, cur_if_stmt)
        }
    }
    if cur_def.parent_edge_kind() != edge::VALUE_SPEC_NAMES {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    let cur_spec = cur_def.parent()
    let cur_decl = cur_spec.parent()
    let spec = assert_as<&ast::ValueSpec>(cur_spec.node())
    if spec.names.length() != 1 or spec.values.length() != 0 or (assert_as<&ast::GenDecl>(cur_decl.node())).specs.length() != 1 {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    if not types::assignable_to(v.object.type(), error_type) {
        return (nil, cur_decl_stmt, cur_if_stmt)
    }
    return (v, cur_decl.parent(), cur_if_stmt)
}
