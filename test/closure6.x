// compile
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/closure6.x
module p

export type Float64Slice = [float]

export function (a: Float64Slice).search1(x: float) -> integer {
    let f = function(q: integer) -> boolean {
        return a[q] >= x
    }
    let mutable i = 0
    if not f(3) {
        i = 5
    }
    return i
}
