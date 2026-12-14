// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package typeindex defines an analyzer that provides a
// [golang.org/x/tools/internal/typesinternal/typeindex.Index].
//
// Like [golang.org/x/tools/go/analysis/passes/inspect], it is
// intended to be used as a helper by other analyzers; it reports no
// diagnostics of its own.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/analysis/typeindex/typeindex.go
module typeindex

import reflect
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/go/analysis/passes/inspect"
import "golang.org/x/tools/go/ast/inspector"
import "golang.org/x/tools/internal/typesinternal/typeindex"

export let analyzer = &analysis::Analyzer {
    name: "typeindex",
    doc: "indexes of type information for later passes",
    url: "https://pkg.go.dev/golang.org/x/tools/internal/analysis/typeindex",
    run: function(pass: &analysis::Pass) -> (any, Error) {
        let inspect = assert_as<&inspector::Inspector>(pass.result_of[inspect::analyzer])
        return (typeindex::new(inspect, pass.pkg, pass.types_info), nil)
    },
    run_despite_errors: true,
    requires: [inspect::analyzer],
    result_type: reflect::type_for<&typeindex::Index>(),
}
