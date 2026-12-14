// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/fibish.x
module main

import fmt

//x:registerparams
//x:noinline
function f(x: integer) -> (integer, integer) {
    if x < 3 {
        return (0, x)
    }
    let (a, b) = f(x - 2)
    let (c, d) = f(x - 1)
    return (a + d, b + c)
}

function main() {
    let x = 40
    let (a, b) = f(x)
    fmt::printf("f(%d)=%d,%d\n", x, a, b)
}
