// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package waitgroup defines an Analyzer that detects simple misuses
// of sync.WaitGroup.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/waitgroup/waitgroup.go
module waitgroup

import embed as _
import go.ast
import reflect
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "waitgroup",
    doc: analyzerutil::must_extract_doc(doc, "waitgroup"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/waitgroup",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "sync") {
        return (nil, nil)
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.with_stack(node_filter, function(n: ast::Node, push: boolean, stack: [ast::Node]) -> boolean {
        if push {
            let call = assert_as<&ast::CallExpr>(n)
            let obj = typeutil::callee(pass.types_info, call)
            if typesinternal::is_method_named(obj, "sync", "WaitGroup", "Add") and has_suffix(stack, want_suffix) and backindex(stack, 1) == (assert_as<&ast::BlockStmt>(backindex(stack, 2))).list[0] {
                pass.reportf(call.lparen, "WaitGroup.Add called from inside new goroutine")
            }
        }
        return true
    })
    return (nil, nil)
}

// go func() {
// wg.Add(1)
// ...
// }()
let want_suffix: [ast::Node] = [
    nil as &ast::GoStmt, nil as &ast::CallExpr, nil as &ast::FuncLit, nil as &ast::BlockStmt,
    nil as &ast::ExprStmt, nil as &ast::CallExpr
]

// has_suffix reports whether stack has the matching suffix,
// considering only node types.
function has_suffix(stack: [ast::Node], suffix: [ast::Node]) -> boolean {
    if stack.length() < suffix.length() {
        return false
    }
    for i in 0..<suffix.length() {
        if reflect::type_of(backindex(stack, i)) != reflect::type_of(backindex(suffix, i)) {
            return false
        }
    }
    return true
}

// backindex is like [slices.Index] but from the back of the slice.
function backindex<T>(slice: [T], i: integer) -> T {
    return slice[slice.length() - 1 - i]
}
