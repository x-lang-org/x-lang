// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test complex numbers,including fmt support.
// Used to crash.

// X 0.0.1 — test/ken/cplx4.x
module main

import fmt

export const R = 5

export const I = 6i

export const C1 = R + I

function want(s: string, w: string) {
    if s != w {
        panic(s + " != " + w)
    }
}

function doprint(c: complex64, w: string) {
    let s = fmt::sprintf("%f", c)
    want(s, w)
}

function main() {
    let mutable s = fmt::sprintf("%f", -C1)
    want(s, "(-5.000000-6.000000i)")
    doprint(C1, "(5.000000+6.000000i)")
    let c1 = C1
    s = fmt::sprintf("%f", c1)
    want(s, "(5.000000+6.000000i)")
    doprint(c1, "(5.000000+6.000000i)")
    let c2 = C1 as complex64
    s = fmt::sprintf("%G", c2)
    want(s, "(5+6i)")
    let c3 = complex(c2.real() + 3, c2.imag() - 5) + c2
    s = fmt::sprintf("%G", c3)
    want(s, "(13+7i)")
    let c4 = complex((c3 / 2).real(), (c3 / 2).imag())
    if c4 != c3 / 2 {
        fmt::printf("BUG: c3 = %G != c4 = %G\n", c3, c4)
        panic(0)
    }
}
