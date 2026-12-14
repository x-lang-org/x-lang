// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure that itabs are unique.
// More explicitly, we require that only one itab structure exists for the pair of
// a given compile-time interface type and underlying concrete type.
// Ensuring this invariant enables fixes for 18492 (improve type switch code).

// X 0.0.1 — test/fixedbugs/issue18595.x
module main

export interface I {
    function m()
}

export interface J {
    function m()
}

export struct T {}

export function (&T).m() {
}

function main() {
    test1()
    test2()
}

function test1() {
    let t = &T {}
    let mutable i1: I = nil
    let mutable i2: I = nil
    let mutable j: interface { function m() } = nil
    i1 = t
    j = t
    i2 = j
    if i1 != i2 {
        panic("interfaces not equal")
    }
}

function test2() {
    let t = &T {}
    let i1 = t as I
    let i2 = t as J as interface { function m() } as I
    if i1 != i2 {
        panic("interfaces not equal")
    }
}
