// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure unsigned shift results get sign-extended correctly.

// X 0.0.1 — test/fixedbugs/issue15175.x
module main

import fmt

function main() {
    let mutable failed = false
    let a6 = 253 as uint8
    {
        let got = a6 >> 0
        if got != 253 {
            fmt::printf("uint8(253)>>0 = %v, wanted 253\n", got)
            failed = true
        }
    }
    {
        let got = f1(0, 2, 1, 0, 0, 1, true)
        if got != 255 {
            fmt::printf("f1(...) = %v, wanted 255\n", got)
            failed = true
        }
    }
    {
        let got = f2(1)
        if got != 242 {
            fmt::printf("f2(...) = %v, wanted 242\n", got)
            failed = true
        }
    }
    {
        let got = f3(false, 0, 0)
        if got != 254 {
            fmt::printf("f3(...) = %v, wanted 254\n", got)
            failed = true
        }
    }
    if failed {
        panic("bad")
    }
}

function f1(mutable a1: uint, a2: int8, mutable a3: int8, mutable a4: int8, mutable a5: uint8, mutable a6: integer, mutable a7: boolean) -> uint8 {
    a5 -= 1
    a4 += ((a2 << a1 << 2) | (a4 ^ (a4 << (a1 & a1)))) - a3
    a6 -= a6 >> (2 + ((a2 as uint32) >> 3))
    a1 += a1
    a3 *= a4 << (a1 | a1) << (((3 as uint16) >> 2) & (1 - 0) & ((1 as uint16) << a5 << 3))
    a7 = a7 or a2 == a4 or (a7 and a7) or a5 == a5 or a7 or a7
    return a5 >> a1
}

function f2(mutable a1: uint8) -> uint8 {
    a1 -= 1
    a1 -= 1
    a1 -= a1 + (a1 << 1) - ((a1 * a1 * a1) << (2 - 0 + (3 | 3) - 1))
    let v1 = (0 * ((2 * 1) ^ 1)) & (((0 as uint) >> a1) + (2 + 0) * ((2 as uint) + 0))
    _ = v1
    return a1 >> (((2 ^ 2) >> (v1 | 2)) + 0)
}

function f3(a1: boolean, a2: uint, mutable a3: int64) -> uint8 {
    a3 -= 1
    let mutable v1 = 1 & (((2 & 1) * (1 ^ 2)) & (((3 * 1) as uint8) >> 0))
    _ = v1
    v1 += v1 - (v1 >> a2) + ((v1 << (a2 ^ a2)) & v1)
    v1 *= v1
    a3 -= 1
    v1 += v1 & v1
    v1 -= 1
    v1 = ((v1 << 0) | (v1 >> 0)) + v1
    return v1 >> 0
}
