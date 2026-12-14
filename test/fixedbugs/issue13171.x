// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue13171.x
module main

import fmt

//x:noinline
function f(x: float) -> float {
    let y = x + 5
    return g(z, y)
}

//x:noinline
function g(b: [byte; 64], y: float) -> float {
    return y
}

let mutable z: [byte; 64]

function main() {
    let got = f(5)
    if got != 10 {
        panic(fmt::sprintf("want 10, got %f", got))
    }
}
