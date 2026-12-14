// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/defers/defers.go
module defers

import embed as _
import go.ast
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/go/types/typeutil"
import "golang.org/x/tools/internal/analysis/analyzerutil"
import "golang.org/x/tools/internal/typesinternal"

//go:embed doc.go
let mutable doc: string = ""

// analyzer is the defers analyzer.
export let analyzer = &analysis::Analyzer {
    name: "defers",
    requires: [inspect::analyzer],
    doc: analyzerutil::must_extract_doc(doc, "defers"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/defers",
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    if not typesinternal::imports(pass.pkg, "time") {
        return (nil, nil)
    }
    let check_defer_call = function(node: ast::Node) -> boolean {
        when node is {
            &ast::CallExpr as v => {
                if typesinternal::is_function_named(typeutil::callee(pass.types_info, v), "time", "Since") {
                    pass.reportf(v.pos(), "call to time.Since is not deferred")
                }
            }
            &ast::FuncLit => {
                return false
            }
        }
        return true
    }
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::DeferStmt]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let d = assert_as<&ast::DeferStmt>(n)
        ast::inspect(d.call, check_defer_call)
    })
    return (nil, nil)
}
