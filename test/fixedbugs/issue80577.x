// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 80577: on riscv64, sign extensions were elided after
// 32-bit instructions that architecturally sign-extend their
// result, but an unsigned-typed value spilled across a call is
// restored with a zero-extending load, losing the elided
// sign extension.

// X 0.0.1 — test/fixedbugs/issue80577.x
module main

import math.bits

let mutable sink: uint32

//x:noinline
function use(x: uint32) {
    sink = x
}

//x:noinline
function mul(a: uint32, b: uint32) -> int64 {
    let p = a * b
    use(p)
    return p as int32 as int64
}

//x:noinline
function div(a: uint32, b: uint32) -> int64 {
    let p = a / b
    use(p)
    return p as int32 as int64
}

//x:noinline
function rem(a: uint32, b: uint32) -> int64 {
    let p = a % b
    use(p)
    return p as int32 as int64
}

//x:noinline
function rot(a: uint32, k: integer) -> int64 {
    let p = bits::rotate_left32(a, k)
    use(p)
    return p as int32 as int64
}

function main() {
    const WANT = -2147483648
    {
        let got = mul(0x8000, 0x10000)
        if got != WANT {
            println("mul: got", got, "want", WANT)
            panic("bad mul")
        }
    }
    {
        let got = div(0x80000000, 1)
        if got != WANT {
            println("div: got", got, "want", WANT)
            panic("bad div")
        }
    }
    {
        let got = rem(0x80000000, 0xffffffff)
        if got != WANT {
            println("rem: got", got, "want", WANT)
            panic("bad rem")
        }
    }
    {
        let got = rot(1, 31)
        if got != WANT {
            println("rot: got", got, "want", WANT)
            panic("bad rot")
        }
    }
}
