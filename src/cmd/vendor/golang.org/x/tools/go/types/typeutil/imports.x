// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/types/typeutil/imports.go
module typeutil

import go.types

// dependencies returns all dependencies of the specified packages.
// Dependent packages appear in topological order: if package P imports
// package Q, Q appears earlier than P in the result.
// The algorithm follows import statements in the order they
// appear in the source code, so the result is a total order.
export function dependencies(pkgs: [&types::Package]...) -> [&types::Package] {
    let mutable result: [&types::Package] = nil
    let mutable seen = ({&types::Package: boolean})::new()
    let mutable visit: ([&types::Package]) -> unit = nil
    visit = function(pkgs: [&types::Package]) {
        for p in pkgs {
            if not seen[p] {
                seen[p] = true
                visit(p.imports())
                result = result.appending(p)
            }
        }
    }
    visit(pkgs)
    return result
}
