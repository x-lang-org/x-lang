// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package inspect defines an Analyzer that provides an AST inspector
// (golang.org/x/tools/go/ast/inspector.Inspector) for the syntax trees
// of a package. It is only a building block for other analyzers.
//
// Example of use in another analysis:
//
//	import (
//		"golang.org/x/tools/go/analysis"
//		"golang.org/x/tools/go/analysis/passes/inspect"
//		"golang.org/x/tools/go/ast/inspector"
//	)
//
//	var Analyzer = &analysis.Analyzer{
//		...
//		Requires:       []*analysis.Analyzer{inspect.Analyzer},
//	}
//
//	func run(pass *analysis.Pass) (interface{}, error) {
//		inspect := pass.ResultOf[inspect.Analyzer].(*inspector.Inspector)
//		inspect.Preorder(nil, func(n ast.Node) {
//			...
//		})
//		return nil, nil
//	}

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/inspect/inspect.go
module inspect

import reflect
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/ast/inspector"

export let analyzer = &analysis::Analyzer {
    name: "inspect",
    doc: "optimize AST traversal for later passes",
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/inspect",
    run: run,
    run_despite_errors: true,
    result_type: reflect::type_for<&inspector::Inspector>(),
}

function run(pass: &analysis::Pass) -> (any, Error) {
    return (inspector::new(pass.files), nil)
}
