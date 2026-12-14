// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/s_sif_sif.x
module main

import fmt

export struct P {
    a: int8,
    x: float,
}

export struct T {
    d: P,
    e: P,
}

//x:registerparams
//x:noinline
export function g(t: T) -> float {
    return ((t.d.a + t.e.a) as float) + t.d.x + t.e.x
}

function main() {
    let x = g(T { d: P { a: 10, x: 20 }, e: P { a: 30, x: 40 } })
    if x != 100.0 {
        fmt::printf("FAIL, Expected 100, got %f\n", x)
    }
}
