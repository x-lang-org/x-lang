// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3907: out of fixed registers in nested byte multiply.
// Used to happen with both 6g and 8g.

// X 0.0.1 — test/fixedbugs/bug456.x
module main

export function f(a: uint8, b: uint8, c: uint8, d: uint8) -> uint8 {
    return a * b * c * d * a * b * c * d * a * b * c * d * a * b * c * d
}

function main() {
    let a: uint8 = 1
    let b: uint8 = 1
    let c: uint8 = 1
    let d: uint8 = 1
    let x = f(a, b, c, d)
    if x != 1 {
        println(x)
        panic("x != 1")
    }
}
