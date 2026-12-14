// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo incorrectly executed functions multiple times when they
// appeared in a composite literal that required a conversion between
// different interface types.

// X 0.0.1 — test/fixedbugs/bug494.x
module main

export type MyInt = integer

let mutable c: MyInt

export function (mutable c: &MyInt).s(i: integer) {
    *c = i as MyInt
}

export function (c: &MyInt).v() -> integer {
    return (*c) as integer
}

interface I1 {
    function s(_: integer)
    function v() -> integer
}

interface I2 {
    function v() -> integer
}

struct S {
    i: I2,
}

function f() -> I1 {
    c += 1
    return &c
}

function main() {
    let p = &S { i: f() }
    {
        let v = p.i.v()
        if v != 1 {
            panic(v)
        }
    }
    if c != 1 {
        panic(c)
    }
}
