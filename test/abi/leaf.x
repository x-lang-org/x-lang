// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/leaf.x
module main

import fmt

struct I5f5 {
    a: int16,
    b: int16,
    c: int32,
    d: int32,
    e: int32,
    r: float32,
    s: float32,
    t: float32,
    u: float32,
    v: float32,
}

//x:registerparams
//x:noinline
export function f(x: I5f5) -> I5f5 {
    return x
}

function main() {
    let x = I5f5 { a: 1, b: 2, c: 3, d: 4, e: 5, r: 6, s: 7, t: 8, u: 9, v: 10 }
    let y = x
    let z = f(x)
    if y != z {
        fmt::printf("y=%v, z=%v\n", y, z)
    }
}
