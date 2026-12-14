// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package nilfunc defines an Analyzer that checks for useless
// comparisons against nil.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/nilfunc/nilfunc.go
module nilfunc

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
    name: "nilfunc",
    doc: analyzerutil::must_extract_doc(doc, "nilfunc"),
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/nilfunc",
    requires: [inspect::analyzer],
    run: run,
}

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
    let node_filter: [ast::Node] = [nil as &ast::BinaryExpr]
    inspect.preorder(node_filter, function(n: ast::Node) {
        let e = assert_as<&ast::BinaryExpr>(n)
        if e.op != token::EQL and e.op != token::NEQ {
            return
        }
        let mutable e2: ast::Expr = nil
        when {
            pass.types_info.types[e.x].is_nil() => {
                e2 = e.y
            }
            pass.types_info.types[e.y].is_nil() => {
                e2 = e.x
            }
            _ => {
                return
            }
        }
        let obj = pass.types_info.uses[typesinternal::used_ident(pass.types_info, e2)]
        {
            let (_, ok) = try_as<&types::Func>(obj)
            if not ok {
                return
            }
        }
        pass.report_rangef(e, "comparison of function %v %v nil is always %v", obj.name(), e.op, e.op == token::NEQ)
    })
    return (nil, nil)
}
