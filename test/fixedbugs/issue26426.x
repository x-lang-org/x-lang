//run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue26426.x
module main

//x:noinline
function f(mutable p: &integer, v: integer, mutable q1: &integer, mutable q2: &integer, r: &boolean) {
    let x = *r
    if x {
        *q1 = 1
    }
    *p = *p + v
    if x {
        *q2 = 1
    }
}

function main() {
    let mutable p: integer = 0
    let mutable q1: integer = 0
    let mutable q2: integer = 0
    let mutable b: boolean = false
    f(&p, 1, &q1, &q2, &b)
    if q1 != 0 or q2 != 0 {
        panic("bad")
    }
}
