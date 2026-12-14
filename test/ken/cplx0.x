// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test trivial, bootstrap-level complex numbers, including printing.

// X 0.0.1 — test/ken/cplx0.x
module main

export const R = 5

export const I = 6i

export const C1 = R + I

function doprint(c: complex64) {
    println(c)
}

function main() {
    println(C1)
    doprint(C1)
    let c1 = C1
    println(c1)
    doprint(c1)
}
