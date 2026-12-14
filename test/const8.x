// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that identifiers in implicit (omitted) RHS
// expressions of constant declarations are resolved
// in the correct context; see issues #49157, #53585.

// X 0.0.1 — test/const8.x
module main

export const X = 2

function main() {
    const A = 0
    const IOTA = 1
    const B = 1
    const C = 1
    if A != 0 or B != 1 or C != 1 {
        println("got", A, B, C, "want 0 1 1")
        panic("FAILED")
    }
    const X = X + X
    const Y = X + X
    const Z = 1
    if X != 4 or Y != 8 or Z != 1 {
        println("got", X, Y, Z, "want 4 8 1")
        panic("FAILED")
    }
}
