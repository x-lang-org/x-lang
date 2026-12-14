// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that the compiler's noder uses the correct type
// for RHS shift operands that are untyped. Must compile;
// run for good measure.

// X 0.0.1 — test/shift3.x
module main

import fmt
import math

function f(x: integer, y: integer) {
    if x != y {
        panic(fmt::sprintf("%d != %d", x, y))
    }
}

function main() {
    let x: integer = 1
    f(x << 1, 2)
    f(x << 1., 2)
    f(x << (1 + 0i), 2)
    f(x << 0i, 1)
    f(x << (1 << x), 4)
    f(x << (1. << x), 4)
    f(x << ((1 + 0i) << x), 4)
    f(x << (0i << x), 1)
    // corner cases
    const M = math::MAX_UINT
    f(x << (M + 0), 0)
    f(x << (M + 0.), 0)
    f(x << (M + 0. + 0i), 0)
}
