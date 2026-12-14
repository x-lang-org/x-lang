// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test composition, decomposition, and reflection on complex numbers.

// X 0.0.1 — test/ken/cplx3.x
module main

import unsafe
import reflect

export const R = 5

export const I = 6i

export const C1 = R + I

function main() {
    let mutable c0 = C1
    c0 = (c0 + c0 + c0) / (c0 + c0 + 3i)
    let r = c0.real()
    let i = c0.imag()
    let mutable d = r - 1.292308
    if d < 0 {
        d = -d
    }
    if d > 1e-6 {
        println(r, "!= 1.292308")
        panic(0)
    }
    d = i + 0.1384615
    if d < 0 {
        d = -d
    }
    if d > 1e-6 {
        println(i, "!= -0.1384615")
        panic(0)
    }
    let c = *((&c0) as unsafe::Pointer as &complex64)
    if c != c0 {
        println(c, "!=", c)
        panic(0)
    }
    let a: any = nil
    {
        let c = reflect::value_of(a)
        when c.kind() is {
            reflect::COMPLEX64 | reflect::COMPLEX128 => {
                let v = c.complex()
                (_, _) = (v as complex64, true)
            }
        }
    }
}
