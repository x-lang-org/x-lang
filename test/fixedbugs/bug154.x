// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug154.x
module main

import fmt

function f0() -> string {
    const F = 3.141592
    return fmt::sprintf("%v", F as float)
}

function f1() -> string {
    const F = 3.141592
    let x = F as float32 as float
    _ = x
    return fmt::sprintf("%v", F as float)
}

function main() {
    let r0 = f0()
    let r1 = f1()
    if r0 != r1 {
        println("r0 =", r0)
        println("r1 =", r1)
        panic("r0 and r1 should be the same")
    }
}
