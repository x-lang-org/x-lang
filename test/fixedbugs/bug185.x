// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug185.x
module main

function g() {
}

function f1() -> (integer, integer) {
    let mutable a: integer = 0
    let mutable b: integer = 0
    (a, b) = (2, 1)
    g()
    return (a, b)
}

function f2() -> (integer, integer) {
    let mutable a: integer = 0
    let mutable b: integer = 0
    (a, b) = (1, 2)
    g()
    return (b, a)
}

function main() {
    let (mutable x, mutable y) = f1()
    if x != 2 or y != 1 {
        println("f1", x, y)
        panic("fail")
    }
    (x, y) = f2()
    if x != 2 or y != 1 {
        println("f2", x, y)
        panic("fail")
    }
}
