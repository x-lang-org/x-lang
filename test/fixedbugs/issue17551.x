// compile
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 17551: inrange optimization failed to preserve type information.

// X 0.0.1 — test/fixedbugs/issue17551.x
module main

import fmt

function main() {
    let (_, x_1) = x()
    fmt::printf("x = %v\n", x_1)
}

export function x() -> (integer, boolean) {
    let ii = 1 as integer
    return (ii, 0 <= ii and ii <= 0x7fffffff)
}
