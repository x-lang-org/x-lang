// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package appends defines an Analyzer that detects
// if there is only one variable in append.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/appends/appends.go
module appends

import embed as _
import go.ast
import go.types
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"

//go:embed doc.go
let mutable doc: string = ""

export let analyzer = &analysis::Analyzer {
    name: "appends",
    doc: analyzerutil::must_extract_doc(doc, "appends"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/appends",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::CallExpr]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let call = assert_as<&ast::CallExpr>(n)
        let (mutable b, ok) = try_as<&types::Builtin>(typeutil::callee(pass.types_info, call))
        if ok and b.object.name() == "append" and call.args.length() == 1 {
            pass.report_rangef(call, "append with no values")
        }
    })
    return (nil, nil)
}
