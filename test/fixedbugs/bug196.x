// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug196.x
module main

let m = { 0: 0, 1: 0 }

let nf = 0

let mutable i: integer

function multi() -> (integer, integer) {
    return (1, 2)
}

function xxx() {
    let c: Channel<integer> = nil
    let (mutable x, mutable ok) = c.receive()
    let m: {integer: integer} = nil
    (x, ok) = m[1]
    let i: any = nil
    let mutable xx: integer = 0
    (xx, ok) = try_as<integer>(i)
    let (a, b) = multi()
    (_, _, _, _, _) = (x, ok, xx, a, b)
}

function f() -> {integer: integer} {
    nf += 1
    return m
}

function g() -> &integer {
    nf += 1
    return &i
}

function main() {
    f()[0] += 1
    f()[1] += 2
    *g() %= 2
    if nf != 3 {
        println("too many calls:", nf)
        panic("fail")
    }
}
