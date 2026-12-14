// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 16515: spilled Duff-adjusted address may be invalid

// X 0.0.1 — test/fixedbugs/issue16515.x
module main

import runtime

export type T = [integer; 62]

let mutable sink: any

//x:noinline
function zero(mutable x: &T) {
    *x = T::zero()
    runtime::gc()
    (*x)[0] = 1
    g()
    *x = T::zero()
}

//x:noinline
// a function with large frame
function g() {
    let x: [integer; 1000] = ([integer; 1000])::zero()
    _ = x
}

function main() {
    let mutable s: struct { a: T, b: [integer; 8192 - 62] } = struct { a: T, b: [integer; 8130] } {}
    sink = &s
    s.a[0] = 2
    zero(&s.a)
    if s.a[0] != 0 {
        println("s.a[0] =", s.a[0])
        panic("zeroing failed")
    }
    let mutable a: T = T::zero()
    a[0] = 2
    zero(&a)
    if a[0] != 0 {
        println("a[0] =", a[0])
        panic("zeroing failed")
    }
}
