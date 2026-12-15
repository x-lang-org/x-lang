// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/unsafefuncs.x
module modernize

import fmt
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/edge"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/goplsexport"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

let unsafe_funcs_analyzer = &analysis::Analyzer {
    name: "unsafefuncs",
    doc: analyzerutil::must_extract_doc(doc, "unsafefuncs"),
    requires: [inspect::analyzer],
    run: unsafefuncs,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#unsafefuncs",
}

function init() {
    goplsexport::unsafe_funcs_modernizer = unsafe_funcs_analyzer
}

function unsafefuncs(pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "unsafe") {
        return (nil, nil)
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let mutable info = pass.types_info
    let t_unsafe_pointer = types::typ[types::UNSAFE_POINTER]
    let is_conversion = function(cur_expr: inspector::Cursor) -> (types::Type, inspector::Cursor) {
        let t: types::Type = nil
        let x = inspector::Cursor {}
        let e = assert_as<ast::Expr>(cur_expr.node())
        {
            let (conv, ok) = try_as<&ast::CallExpr>(ast::unparen(e))
            if ok and conv.args.length() == 1 {
                {
                    let tv = pass.types_info.types[conv.fun]
                    if tv.is_type() {
                        return (tv.type, cur_expr.child_at(edge::CALL_EXPR_ARGS, 0))
                    }
                }
            }
        }
        return (t, x)
    }
    for cur_sum in inspect.root().preorder(nil as &ast::BinaryExpr) {
        {
            let (mutable sum, ok) = try_as<&ast::BinaryExpr>(cur_sum.node())
            if ok and sum.op == token::ADD and types::identical(info.type_of(sum.x), types::typ[types::UINTPTR]) and cur_sum.parent_edge_kind() == edge::CALL_EXPR_ARGS {
                let cur_x = cur_sum.child_at(edge::BINARY_EXPR_X, -1)
                let cur_y = cur_sum.child_at(edge::BINARY_EXPR_Y, -1)
                let cur_result = cur_sum.parent()
                {
                    let (t, _) = is_conversion(cur_result)
                    if not (t != nil and types::identical(t, t_unsafe_pointer)) {
                        continue
                    }
                }
                let (_, cur_ptr) = is_conversion(cur_x)
                if not cur_ptr.valid() {
                    continue
                }
                let ptr = assert_as<ast::Expr>(cur_ptr.node())
                if not types::identical(info.type_of(ptr), t_unsafe_pointer) {
                    continue
                }
                let file = astutil::enclosing_file(cur_sum)
                if not analyzerutil::file_uses_go_version(pass, file, versions::GO1_17) {
                    continue
                }
                let (unsafedot, mutable edits) = refactor::add_import(info, file, "unsafe", "unsafe", "Add", sum.pos())
                edits = edits.extend(delete_conv(cur_result))
                edits = edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: sum.pos(), end: ptr.pos(), new_text: fmt::appendf(nil, "%sAdd(", unsafedot) }, analysis::TextEdit { pos: ptr.end(), end: sum.y.pos(), new_text: ", " as [byte] }, analysis::TextEdit { pos: sum.y.end(), end: sum.y.end(), new_text: ")" as [byte] } })
                {
                    let (t, _) = is_conversion(cur_y)
                    if t != nil and is_integer(t) {
                        edits = edits.extend(delete_conv(cur_y))
                    }
                }
                pass.report(analysis::Diagnostic {
                    pos: sum.pos(),
                    end: sum.end(),
                    message: "pointer + integer can be simplified using unsafe.Add",
                    suggested_fixes: [analysis::SuggestedFix { message: "Simplify pointer addition using unsafe.Add", text_edits: edits }],
                })
            }
        }
    }
    return (nil, nil)
}

// delete_conv returns edits for changing T(x) to x, respecting precedence.
function delete_conv(cur: inspector::Cursor) -> [analysis::TextEdit] {
    let mutable conv = assert_as<&ast::CallExpr>(cur.node())
    let uses_prec = function(n: ast::Node) -> boolean {
        when n is {
            &ast::BinaryExpr | &ast::UnaryExpr => {
                return true
            }
        }
        return false
    }
    if uses_prec(cur.parent().node()) and uses_prec(conv.args[0]) {
        return [analysis::TextEdit { pos: conv.fun.pos(), end: conv.fun.end() }]
    }
    return [analysis::TextEdit { pos: conv.pos(), end: conv.args[0].pos() }, analysis::TextEdit { pos: conv.args[0].end(), end: conv.end() }]
}
