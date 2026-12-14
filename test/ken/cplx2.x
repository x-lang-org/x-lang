// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test arithmetic on complex numbers, including multiplication and division.

// X 0.0.1 — test/ken/cplx2.x
module main

export const R = 5

export const I = 6i

export const C1 = R + I

export const C2 = R - I

export const C3 = -(R + I)

export const C4 = -(R - I)

export const C5 = C1 + R

export const C6 = C1 + I

export const CA = C5 + C6

export const CB = C5 - C6

export const CC = C5 * C6

export const CD = C5 / C6

export const CE = CD * C6

function main() {
    let r: complex32 = 5 + 0i
    if r != R {
        println("opcode 1", r, R)
        panic("fail")
    }
    let i: complex32 = 6i
    if i != I {
        println("opcode 2", i, I)
        panic("fail")
    }
    let c1 = r + i
    if c1 != C1 {
        println("opcode x", c1, C1)
        panic("fail")
    }
    let c2 = r - i
    if c2 != C2 {
        println("opcode x", c2, C2)
        panic("fail")
    }
    let c3 = -(r + i)
    if c3 != C3 {
        println("opcode x", c3, C3)
        panic("fail")
    }
    let c4 = -(r - i)
    if c4 != C4 {
        println("opcode x", c4, C4)
        panic("fail")
    }
    let c5 = c1 + r
    if c5 != C5 {
        println("opcode x", c5, C5)
        panic("fail")
    }
    let c6 = c1 + i
    if c6 != C6 {
        println("opcode x", c6, C6)
        panic("fail")
    }
    let ca = c5 + c6
    if ca != CA {
        println("opcode x", ca, CA)
        panic("fail")
    }
    let cb = c5 - c6
    if cb != CB {
        println("opcode x", cb, CB)
        panic("fail")
    }
    let cc = c5 * c6
    if cc != CC {
        println("opcode x", cc, CC)
        panic("fail")
    }
    let cd = c5 / c6
    if cd != CD {
        println("opcode x", cd, CD)
        panic("fail")
    }
    let ce = cd * c6
    if ce != CE {
        println("opcode x", ce, CE)
        panic("fail")
    }
    let r32 = (ce as complex32).real()
    if r32 != CE.real() as float32 {
        println("real(complex64(ce))", r32, CE.real())
        panic("fail")
    }
    let r64 = (ce as complex64).real()
    if r64 != CE.real() {
        println("real(complex128(ce))", r64, CE.real())
        panic("fail")
    }
}
