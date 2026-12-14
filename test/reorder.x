// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test reordering of assignments.

// X 0.0.1 — test/reorder.x
module main

import fmt

function main() {
    p1()
    p2()
    p3()
    p4()
    p5()
    p6()
    p7()
    p8()
    p9()
    p10()
    p11()
}

let mutable gx: [integer]

function f(i: integer) -> integer {
    return gx[i]
}

function check(x: [integer], x0: integer, x1: integer, x2: integer) {
    if x[0] != x0 or x[1] != x1 or x[2] != x2 {
        fmt::printf("%v, want %d,%d,%d\n", x, x0, x1, x2)
        panic("failed")
    }
}

function check3(x: integer, y: integer, z: integer, xx: integer, yy: integer, zz: integer) {
    if x != xx or y != yy or z != zz {
        fmt::printf("%d,%d,%d, want %d,%d,%d\n", x, y, z, xx, yy, zz)
        panic("failed")
    }
}

function p1() {
    let mutable x = [1, 2, 3]
    let mutable i = 0
    (i, x[i]) = (1, 100)
    _ = i
    check(x, 100, 2, 3)
}

function p2() {
    let mutable x = [1, 2, 3]
    let mutable i = 0
    (x[i], i) = (100, 1)
    _ = i
    check(x, 100, 2, 3)
}

function p3() {
    let mutable x = [1, 2, 3]
    let mutable y = x
    gx = x
    (x[1], y[0]) = (f(0), f(1))
    check(x, 2, 1, 3)
}

function p4() {
    let mutable x = [1, 2, 3]
    let mutable y = x
    gx = x
    (x[1], y[0]) = (gx[0], gx[1])
    check(x, 2, 1, 3)
}

function p5() {
    let mutable x = [1, 2, 3]
    let y = x
    let mutable p = &x[0]
    let mutable q = &x[1]
    (*p, *q) = (x[1], y[0])
    check(x, 2, 1, 3)
}

function p6() {
    let mutable x = 1
    let mutable y = 2
    let z = 3
    let mutable px = &x
    let mutable py = &y
    (*px, *py) = (y, x)
    check3(x, y, z, 2, 1, 3)
}

function f1(x: integer, y: integer, z: integer) -> (integer, integer, integer) {
    return (x, y, z)
}

function f2() -> (integer, integer, integer) {
    return f1(2, 1, 3)
}

function p7() {
    let (x, y, z) = f2()
    check3(x, y, z, 2, 1, 3)
}

function p8() {
    let mutable m = ({integer: integer})::new()
    m[0] = m.length()
    if m[0] != 0 {
        panic(m[0])
    }
}

// Issue #13433: Left-to-right assignment of OAS2XXX nodes.
function p9() {
    let mutable x: boolean = false
    (x, x) = fn()
    check_oas2_xxx(x, "x, x = fn()")
    let c = Channel<boolean>::new(10)
    c.send(false)
    (x, x) = c.receive()
    check_oas2_xxx(x, "x, x <-c")
    let m = { 0: false }
    (x, x) = m[0]
    check_oas2_xxx(x, "x, x = m[0]")
    let i: any = false
    (x, x) = try_as<boolean>(i)
    check_oas2_xxx(x, "x, x = i.(bool)")
}

//x:noinline
function fn() -> (boolean, boolean) {
    return (false, true)
}

// checks the order of OAS2XXX.
function check_oas2_xxx(x: boolean, s: string) {
    if not x {
        fmt::printf("%s; got=(false); want=(true)\n", s)
        panic("failed")
    }
}

//x:noinline
function fp() -> (&integer, integer) {
    return (nil, 42)
}

function p10() {
    let mutable p = &integer::zero()
    (p, *p) = fp()
}

function p11() {
    let i: any = nil
    let mutable p = &boolean::zero()
    (p, *p) = try_as<&boolean>(i)
}
