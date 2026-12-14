// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7044: bad AMOVFD and AMOVDF assembly generation on
// arm for registers above 7.

// X 0.0.1 — test/fixedbugs/issue7044.x
module main

import fmt
import reflect

function f() -> [float32; 16] {
    let f0 = 1 as float32
    let f1 = 1 as float32
    let f2 = 1 as float32
    let f3 = 1 as float32
    let f4 = 1 as float32
    let f5 = 1 as float32
    let f6 = 1 as float32
    let f7 = 1 as float32
    let f8 = 1 as float32
    let f9 = 1 as float32
    let f10 = 1 as float32
    let f11 = 1 as float32
    let f12 = 1 as float32
    let f13 = 1 as float32
    let f14 = 1 as float32
    let f15 = 1 as float32
    let d0 = f0 as float
    let d1 = f1 as float
    let d2 = f2 as float
    let d3 = f3 as float
    let d4 = f4 as float
    let d5 = f5 as float
    let d6 = f6 as float
    let d7 = f7 as float
    let d8 = f8 as float
    let d9 = f9 as float
    let d10 = f10 as float
    let d11 = f11 as float
    let d12 = f12 as float
    let d13 = f13 as float
    let d14 = f14 as float
    let d15 = f15 as float
    let g0 = d0 as float32
    let g1 = d1 as float32
    let g2 = d2 as float32
    let g3 = d3 as float32
    let g4 = d4 as float32
    let g5 = d5 as float32
    let g6 = d6 as float32
    let g7 = d7 as float32
    let g8 = d8 as float32
    let g9 = d9 as float32
    let g10 = d10 as float32
    let g11 = d11 as float32
    let g12 = d12 as float32
    let g13 = d13 as float32
    let g14 = d14 as float32
    let g15 = d15 as float32
    let e0 = g0 as float
    let e1 = g1 as float
    let e2 = g2 as float
    let e3 = g3 as float
    let e4 = g4 as float
    let e5 = g5 as float
    let e6 = g6 as float
    let e7 = g7 as float
    let e8 = g8 as float
    let e9 = g9 as float
    let e10 = g10 as float
    let e11 = g11 as float
    let e12 = g12 as float
    let e13 = g13 as float
    let e14 = g14 as float
    let e15 = g15 as float
    return ([float32; 16]) { e0 as float32, e1 as float32, e2 as float32, e3 as float32, e4 as float32, e5 as float32, e6 as float32, e7 as float32, e8 as float32, e9 as float32, e10 as float32, e11 as float32, e12 as float32, e13 as float32, e14 as float32, e15 as float32 }
}

function main() {
    let want = ([float32; 16]) { 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1 }
    let got = f()
    if not reflect::deep_equal(got, want) {
        fmt::printf("f() = %#v; want %#v\n", got, want)
    }
}
