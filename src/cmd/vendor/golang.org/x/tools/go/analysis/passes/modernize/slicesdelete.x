// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/slicesdelete.go
module modernize

import go.ast
import go.constant
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

// Warning: this analyzer is not safe to enable by default (not nil-preserving).
export let slices_delete_analyzer = &analysis::Analyzer {
    name: "slicesdelete",
    doc: analyzerutil::must_extract_doc(doc, "slicesdelete"),
    requires: [inspect::analyzer],
    run: slicesdelete,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#slicesdelete",
}

// The slicesdelete pass attempts to replace instances of append(s[:i], s[i+k:]...)
// with slices.Delete(s, i, i+k) where k is some positive constant.
// Other variations that will also have suggested replacements include:
// append(s[:i-1], s[i:]...) and append(s[:i+k1], s[i+k2:]) where k2 > k1.
function slicesdelete(pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "slices", "runtime") {
        return (nil, nil)
    }
    let mutable info = pass.types_info
    let report = function(file: &ast::File, mutable call: &ast::CallExpr, slice1: &ast::SliceExpr, slice2: &ast::SliceExpr) {
        let insert = function(pos: token::Pos, text: string) -> analysis::TextEdit {
            return analysis::TextEdit { pos: pos, end: pos, new_text: text as [byte] }
        }
        let is_int_expr = function(e: ast::Expr) -> boolean {
            return types::identical(types::default(info.type_of(e)), builtin_int.type())
        }
        let is_int_shadowed = function() -> boolean {
            let mutable scope = info.scopes[file].innermost(call.lparen)
            {
                let (_, obj) = scope.lookup_parent("int", call.lparen)
                if obj != builtin_int {
                    return true
                }
            }
            return false
        }
        let (prefix, mutable edits) = refactor::add_import(info, file, "slices", "slices", "Delete", call.pos())
        if is_int_shadowed() and (not is_int_expr(slice1.high) or not is_int_expr(slice2.low)) {
            return
        }
        if not is_int_expr(slice1.high) {
            edits = edits.appending_all([insert(slice1.high.pos(), "int("), insert(slice1.high.end(), ")")])
        }
        if not is_int_expr(slice2.low) {
            edits = edits.appending_all([insert(slice2.low.pos(), "int("), insert(slice2.low.end(), ")")])
        }
        pass.report(analysis::Diagnostic {
            pos: call.pos(),
            end: call.end(),
            message: "Replace append with slices.Delete",
            suggested_fixes: [analysis::SuggestedFix { message: "Replace append with slices.Delete", text_edits: edits.extend([
                analysis::TextEdit { pos: call.fun.pos(), end: call.fun.end(), new_text: (prefix + "Delete") as [byte] },
                analysis::TextEdit { pos: call.ellipsis, end: call.ellipsis + ("...".length() as token::Pos) },
                analysis::TextEdit { pos: slice2.x.pos(), end: slice2.x.end() },
                analysis::TextEdit { pos: slice1.x.end(), new_text: ", " as [byte] },
                analysis::TextEdit { pos: slice1.lbrack, end: slice1.high.pos() },
                analysis::TextEdit { pos: slice1.rbrack, end: slice1.rbrack + 1 },
                analysis::TextEdit { pos: slice2.lbrack, end: slice2.lbrack + 1 },
                analysis::TextEdit { pos: slice2.low.end(), end: slice2.rbrack + 1 }
            ]) }],
        })
    }
    for cur_file in files_using_go_version(pass, versions::GO1_21) {
        let file = assert_as<&ast::File>(cur_file.node())
        for cur_call in cur_file.preorder(nil as &ast::CallExpr) {
            let call = assert_as<&ast::CallExpr>(cur_call.node())
            {
                let (id, ok) = try_as<&ast::Ident>(call.fun)
                if ok and call.args.length() == 2 {
                    if call.ellipsis.is_valid() and info.uses[id] == builtin_append {
                        let (slice1, ok1) = try_as<&ast::SliceExpr>(call.args[0])
                        let (slice2, ok2) = try_as<&ast::SliceExpr>(call.args[1])
                        if ok1 and slice1.low == nil and not slice1.slice3 and ok2 and slice2.high == nil and not slice2.slice3 and astutil::equal_syntax(slice1.x, slice2.x) and typesinternal::no_effects(info, slice1.x) and increasing_slice_indices(info, slice1.high, slice2.low) {
                            report(file, call, slice1, slice2)
                        }
                    }
                }
            }
        }
    }
    return (nil, nil)
}

// Given two slice indices a and b, returns true if we can verify that a < b.
// It recognizes certain forms such as i+k1 < i+k2 where k1 < k2.
function increasing_slice_indices(info: &types::Info, a: ast::Expr, b: ast::Expr) -> boolean {
    let split = function(e: ast::Expr) -> (ast::Expr, constant::Value) {
        {
            let (binary, ok) = try_as<&ast::BinaryExpr>(e)
            if ok and (binary.op == token::SUB or binary.op == token::ADD) {
                {
                    let k = info.types[binary.y].value
                    if k != nil {
                        return (binary.x, constant::unary_op(binary.op, k, 0))
                    }
                }
            }
        }
        return (e, constant::make_int64(0))
    }
    let mutable ak = info.types[a].value
    let mutable bk = info.types[b].value
    if ak != nil or bk != nil {
        return ak != nil and bk != nil and constant::compare(ak, token::LSS, bk)
    }
    let mutable ai: ast::Expr = nil
    (ai, ak) = split(a)
    let mutable bi: ast::Expr = nil
    (bi, bk) = split(b)
    return astutil::equal_syntax(ai, bi) and constant::compare(ak, token::LSS, bk)
}
