// run
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue66066.x
module main

import fmt

function main() {
    test_mod()
    test_mul()
}

//x:noinline
function mod3(x: uint32) -> uint64 {
    return (x % 3) as uint64
}

function test_mod() {
    let got = mod3((1 << 32) - 1)
    let want = (((1 << 32) - 1) % 3) as uint64
    if got != want {
        fmt::printf("testMod: got %x want %x\n", got, want)
    }
}

//x:noinline
function mul3(a: uint32) -> uint64 {
    return (a * 3) as uint64
}

function test_mul() {
    let got = mul3((1 << 32) - 1)
    let want = (((1 << 32) - 1) * 3 - (2 << 32)) as uint64
    if got != want {
        fmt::printf("testMul: got %x want %x\n", got, want)
    }
}
