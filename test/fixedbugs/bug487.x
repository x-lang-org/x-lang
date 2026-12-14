// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// The gccgo compiler did not reliably report mismatches between the
// number of function results and the number of expected results.

// X 0.0.1 — test/fixedbugs/bug487.x
module p

export function g() -> (integer, integer, integer) {
    return (0, 0, 0)
}

export function f() {
    let (mutable a, mutable b) = g()
    (a, b) = g()
    (_, _) = (a, b)
}

export function h() -> (integer, integer) {
    return g()
}
