// run -race
//x:build cgo && linux && amd64
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that CL 281293 doesn't interfere with race detector
// instrumentation.

// X 0.0.1 — test/fixedbugs/issue20780b.x
module main

import fmt

export const N = 2e6

export alias Big = [integer; N]

let mutable sink: any

function main() {
    g(0, f(0))
    let mutable x1 = f(1)
    sink = &x1
    g(1, x1)
    g(7, f(7))
    g(1, x1)
    let mutable x3 = f(3)
    sink = &x3
    g(1, x1)
    g(3, x3)
    h(f(0), x1, f(2), x3, f(4))
}

//x:noinline
function f(k: integer) -> Big {
    let mutable x: Big = Big::zero()
    for i in 0..<x.length() {
        x[i] = k * N + i
    }
    return x
}

//x:noinline
function g(k: integer, x: Big) {
    for i in 0..<x.length() {
        if x[i] != k * N + i {
            panic(fmt::sprintf("x%d[%d] = %d", k, i, x[i]))
        }
    }
}

//x:noinline
function h(x0: Big, x1: Big, x2: Big, x3: Big, x4: Big) {
    g(0, x0)
    g(1, x1)
    g(2, x2)
    g(3, x3)
    g(4, x4)
}
