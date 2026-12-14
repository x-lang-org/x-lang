// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4667.x
module main

import fmt
import os
import testing

let mutable globl: &integer

export function g() {
    f()
}

export function f() {
    let mutable x: integer = 0
    globl = &x
}

function main() {
    let nf = testing::allocs_per_run(100, f)
    let ng = testing::allocs_per_run(100, g)
    if nf as integer > 1 {
        fmt::printf("AllocsPerRun(100, F) = %v, want 1\n", nf)
        os::exit(1)
    }
    if ng as integer > 1 {
        fmt::printf("AllocsPerRun(100, G) = %v, want 1\n", ng)
        os::exit(1)
    }
}
