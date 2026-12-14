// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/spills3.x
module main

import fmt

struct I4 {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
}

//x:noinline
function spills(px: &I4) {
}

//x:registerparams
//x:noinline
export function f(x: I4) -> I4 {
    let ab = x.a + x.b
    let bc = x.b + x.c
    let cd = x.c + x.d
    let ad = x.a + x.d
    let ba = x.a - x.b
    let cb = x.b - x.c
    let dc = x.c - x.d
    let da = x.a - x.d
    let mutable i = I4 { a: ab * bc + da, b: cd * ad + cb, c: ba * cb + ad, d: dc * da + bc }
    spills(&i)
    return i
}

function main() {
    let x = I4 { a: 1, b: 2, c: 3, d: 4 }
    let y = x
    let z = f(x)
    if z != I4 { a: 12, b: 34, c: 6, d: 8 } {
        fmt::printf("y=%v, z=%v\n", y, z)
    }
}
