// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6750.x
module main

import fmt

function printmany(nums: [integer]...) {
    for (i, n) in nums {
        fmt::printf("%d: %d\n", i, n)
    }
    fmt::printf("\n")
}

function main() {
    printmany(1, 2, 3)
    printmany([1, 2, 3]...)
    printmany(1, "abc", [2, 3]...)
}
