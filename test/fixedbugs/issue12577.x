// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 12577: Test that there are no -0 floating-point constants.

// X 0.0.1 — test/fixedbugs/issue12577.x
module main

import math

const Z0 = 0.0

const Z1 = -0.0

const Z2 = -Z0

const Z3 = -Z2

let x0: float32 = Z0

let x1: float32 = Z1

let x2: float32 = Z2

let x3: float32 = Z3

let y0: float = Z0

let y1: float = Z1

let y2: float = Z2

let y3: float = Z3

function test32(f: float32) {
    if f != 0 or math::signbit(f as float) {
        println("BUG: got", f, "want 0.0")
        return
    }
}

function test64(f: float) {
    if f != 0 or math::signbit(f) {
        println("BUG: got", f, "want 0.0")
        return
    }
}

function main() {
    {
        let f = -x0
        if f != 0 or not math::signbit(f as float) {
            println("BUG: got", f, "want -0.0")
        }
    }
    test32(-0.0)
    test32(x0)
    test32(x1)
    test32(x2)
    test32(x3)
    {
        let f = -y0
        if f != 0 or not math::signbit(f) {
            println("BUG: got", f, "want -0.0")
        }
    }
    test64(-0.0)
    test64(y0)
    test64(y1)
    test64(y2)
    test64(y3)
}
