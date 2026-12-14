// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package unsafeptr defines an Analyzer that checks for invalid
// conversions of uintptr to unsafe.Pointer.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/unsafeptr/unsafeptr.go
module unsafeptr

import embed as _
import go.ast
import go.token
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "unsafeptr",
    doc: analyzerutil::must_extract_doc(doc, "unsafeptr"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/unsafeptr",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr, nil as &ast::StarExpr, nil as &ast::UnaryExpr]
    inspect.preorder(node_filter, function(n: ast::Node) {
        when n is {
            &ast::CallExpr as x => {
                if x.args.length() == 1 and has_basic_type(pass.types_info, x.fun, types::UNSAFE_POINTER) and has_basic_type(pass.types_info, x.args[0], types::UINTPTR) and not is_safe_uintptr(pass.types_info, x.args[0]) {
                    pass.report_rangef(x, "possible misuse of unsafe.Pointer")
                }
            }
            &ast::StarExpr as x => {
                {
                    let t = pass.types_info.types[x].type
                    if is_reflect_header(t) {
                        pass.report_rangef(x, "possible misuse of %s", t)
                    }
                }
            }
            &ast::UnaryExpr as x => {
                if x.op != token::AND {
                    return
                }
                {
                    let t = pass.types_info.types[x.x].type
                    if is_reflect_header(t) {
                        pass.report_rangef(x, "possible misuse of %s", t)
                    }
                }
            }
        }
    })
    return (nil, nil)
}

// is_safe_uintptr reports whether x - already known to be a uintptr -
// is safe to convert to unsafe.Pointer.
function is_safe_uintptr(info: &types::Info, x: ast::Expr) -> boolean {
    when ast::unparen(x) is {
        &ast::SelectorExpr as x => {
            if x.sel.name != "Data" {
                break
            }
            let (mutable pt, ok) = try_as<&types::Pointer>(types::unalias(info.types[x.x].type))
            if ok and is_reflect_header(pt.elem()) {
                return true
            }
        }
        &ast::CallExpr as x => {
            if x.args.length() != 0 {
                break
            }
            let (sel, ok) = try_as<&ast::SelectorExpr>(x.fun)
            if not ok {
                break
            }
            when sel.sel.name is {
                "Pointer" | "UnsafeAddr" => {
                    if typesinternal::is_type_named(info.types[sel.x].type, "reflect", "Value") {
                        return true
                    }
                }
            }
        }
    }
    return is_safe_arith(info, x)
}

// is_safe_arith reports whether x is a pointer arithmetic expression that is safe
// to convert to unsafe.Pointer.
function is_safe_arith(info: &types::Info, x: ast::Expr) -> boolean {
    when ast::unparen(x) is {
        &ast::CallExpr as x => {
            return x.args.length() == 1 and has_basic_type(info, x.fun, types::UINTPTR) and has_basic_type(info, x.args[0], types::UNSAFE_POINTER)
        }
        &ast::BinaryExpr as x => {
            when x.op is {
                token::ADD | token::SUB | token::AND_NOT => {
                    return is_safe_arith(info, x.x) and not is_safe_arith(info, x.y)
                }
            }
        }
    }
    return false
}

// has_basic_type reports whether x's type is a types.Basic with the given kind.
function has_basic_type(info: &types::Info, x: ast::Expr, kind: types::BasicKind) -> boolean {
    let mutable t = info.types[x].type
    if t != nil {
        t = t.underlying()
    }
    let (mutable b, ok) = try_as<&types::Basic>(t)
    return ok and b.kind() == kind
}

// is_reflect_header reports whether t is reflect.SliceHeader or reflect.StringHeader.
function is_reflect_header(t: types::Type) -> boolean {
    return typesinternal::is_type_named(t, "reflect", "SliceHeader", "StringHeader")
}
