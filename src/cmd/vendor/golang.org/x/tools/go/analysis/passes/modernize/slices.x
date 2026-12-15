// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/go/analysis/passes/modernize/slices.x
module modernize

import fmt
import go.ast
import go.types
import slices
import strconv
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/astutil"
import "golang.org/x/tools/internal/refactor"
import "golang.org/x/tools/internal/typesinternal"
import "golang.org/x/tools/internal/versions"

// Warning: this analyzer is not safe to enable by default.
export let append_clipped_analyzer = &analysis::Analyzer {
    name: "appendclipped",
    doc: analyzerutil::must_extract_doc(doc, "appendclipped"),
    requires: [inspect::analyzer],
    run: appendclipped,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/modernize#appendclipped",
}

// The appendclipped pass offers to simplify a tower of append calls:
// append(append(append(base, a...), b..., c...)
// with a call to go1.21's slices.Concat(base, a, b, c), or simpler
// replacements such as slices.Clone(a) in degenerate cases.
// We offer bytes.Clone in preference to slices.Clone where
// appropriate, if the package already imports "bytes";
// their behaviors are identical.
// The base expression must denote a clipped slice (see [isClipped]
// for definition), otherwise the replacement might eliminate intended
// side effects to the base slice's array.
// Examples:
// append(append(append(x[:0:0], a...), b...), c...) -> slices.Concat(a, b, c)
// append(append(slices.Clip(a), b...)               -> slices.Concat(a, b)
// append([]T{}, a...)                               -> slices.Clone(a)
// append([]string(nil), os.Environ()...)            -> os.Environ()
// The fix does not always preserve nilness the of base slice when the
// addends (a, b, c) are all empty (see #73557).
function appendclipped(pass: &analysis::Pass) -> (any, Error) {
    if within(pass, "slices", "bytes", "runtime") {
        return (nil, nil)
    }
    let mutable info = pass.types_info
    let simplify_append_ellipsis = function(file: &ast::File, mutable call: &ast::CallExpr, base: ast::Expr, mutable slice_args: [ast::Expr]) {
        let (clipped, empty) = clipped_slice(info, base)
        if clipped == nil {
            return
        }
        let base_type = info.type_of(base)
        for arg in slice_args {
            if not types::identical(info.type_of(arg), base_type) {
                return
            }
        }
        if not empty {
            slice_args = slice_args.appending(clipped)
        }
        slices::reverse(slice_args)
        if slice_args.length() == 1 {
            let s = slice_args[0]
            {
                let (scall, ok) = try_as<&ast::CallExpr>(s)
                if ok {
                    let obj = typeutil::callee(info, scall)
                    if typesinternal::is_function_named(obj, "os", "Environ") {
                        pass.report(analysis::Diagnostic {
                            pos: call.pos(),
                            end: call.end(),
                            message: "Redundant clone of os.Environ()",
                            suggested_fixes: [analysis::SuggestedFix { message: "Eliminate redundant clone", text_edits: [analysis::TextEdit { pos: call.pos(), end: call.end(), new_text: astutil::format(pass.fset, s) as [byte] }] }],
                        })
                        return
                    }
                }
            }
            let file_imports = function(path: string) -> boolean {
                return slices::contains_func(file.imports, function(spec: &ast::ImportSpec) -> boolean {
                    return first(strconv::unquote(spec.path.value)) == path
                })
            }
            let clonepkg = cond(types::identical(info.type_of(call), byte_slice_type) and not file_imports("slices") and file_imports("bytes"), "bytes", "slices")
            let (prefix, import_edits) = refactor::add_import(info, file, clonepkg, clonepkg, "Clone", call.pos())
            let message = fmt::sprintf("Replace append with %s.Clone", clonepkg)
            pass.report(analysis::Diagnostic {
                pos: call.pos(),
                end: call.end(),
                message: message,
                suggested_fixes: [analysis::SuggestedFix { message: message, text_edits: import_edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: call.pos(), end: call.end(), new_text: fmt::appendf(nil, "%sClone(%s)", prefix, astutil::format(pass.fset, s)) } }) }],
            })
            return
        }
        let (prefix, import_edits) = refactor::add_import(info, file, "slices", "slices", "Concat", call.pos())
        pass.report(analysis::Diagnostic {
            pos: call.pos(),
            end: call.end(),
            message: "Replace append with slices.Concat",
            suggested_fixes: [analysis::SuggestedFix { message: "Replace append with slices.Concat", text_edits: import_edits.extend(([analysis::TextEdit]) { analysis::TextEdit { pos: call.pos(), end: call.end(), new_text: fmt::appendf(nil, "%sConcat(%s)", prefix, format_exprs(pass.fset, slice_args)) } }) }],
        })
    }
    let mutable skip = ({&ast::CallExpr: boolean})::new()
    for cur_file in files_using_go_version(pass, versions::GO1_21) {
        let file = assert_as<&ast::File>(cur_file.node())
        for cur_call in cur_file.preorder(nil as &ast::CallExpr) {
            let call = assert_as<&ast::CallExpr>(cur_call.node())
            if skip[call] {
                continue
            }
            let mutable base = call as ast::Expr
            let mutable slices = nil as [ast::Expr]
            label 'again:
            {
                let (call, ok) = try_as<&ast::CallExpr>(base)
                if ok {
                    {
                        let (id, ok) = try_as<&ast::Ident>(call.fun)
                        if ok and call.ellipsis.is_valid() and call.args.length() == 2 and info.uses[id] == builtin_append {
                            (base, slices) = (call.args[0], slices.appending(call.args[1]))
                            skip[call] = true
                            jump 'again
                        }
                    }
                }
            }
            if slices.length() > 0 {
                simplify_append_ellipsis(file, call, base, slices)
            }
        }
    }
    return (nil, nil)
}

// clipped_slice returns res != nil if e denotes a slice that is
// definitely clipped, that is, its s.length()==s.capacity().
// The value of res is either the same as e or is a subexpression of e
// that denotes the same slice but without the clipping operation.
// In addition, it reports whether the slice is definitely empty.
// Examples of clipped slices:
// x[:0:0]				(empty)
// []T(nil)			(empty)
// Slice{}				(empty)
// x[:x.length():x.length()]		(nonempty)  res=x
// x[:k:k]	 	         	(nonempty)
// slices.Clip(x)			(nonempty)  res=x
// TODO(adonovan): Add a check that the expression x has no side effects in
// case x[:x.length():x.length()] -> x. Now the program behavior may change.
function clipped_slice(info: &types::Info, e: ast::Expr) -> (ast::Expr, boolean) {
    let mutable res: ast::Expr = nil
    let mutable empty: boolean = false
    when e is {
        &ast::SliceExpr as e => {
            if e.slice3 and e.high != nil and e.max != nil and astutil::equal_syntax(e.high, e.max) {
                res = e
                empty = is_zero_int_const(info, e.high)
                {
                    let (call, ok) = try_as<&ast::CallExpr>(e.high)
                    if ok and typeutil::callee(info, call) == builtin_len and astutil::equal_syntax(call.args[0], e.x) {
                        res = e.x
                    }
                }
                return (res, empty)
            }
            return (res, empty)
        }
        &ast::CallExpr as e => {
            if info.types[e.fun].is_type() and is<&ast::Ident>(e.args[0]) and info.uses[assert_as<&ast::Ident>(e.args[0])] == builtin_nil {
                return (e, true)
            }
            let obj = typeutil::callee(info, e)
            if typesinternal::is_function_named(obj, "slices", "Clip") {
                return (e.args[0], false)
            }
        }
        &ast::CompositeLit as e => {
            if e.elts.length() == 0 {
                return (e, true)
            }
        }
    }
    return (nil, false)
}
