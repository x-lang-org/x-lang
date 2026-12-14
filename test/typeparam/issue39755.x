// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// copied from cmd/compile/internal/types2/testdata/fixedbugs/issue39755.go

// X 0.0.1 — test/typeparam/issue39755.x
module p

function _<T>(x: T) {
    _ = x == nil
}

export interface PathParamsConstraint = {string: string} | [struct { key: string, value: string }]

export struct PathParams<T: PathParamsConstraint> {
    t: T,
}

export function (pp: &PathParams<T>).is_nil() -> boolean {
    return pp.t == nil
}
