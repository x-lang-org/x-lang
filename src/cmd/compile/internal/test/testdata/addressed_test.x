// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import fmt
import testing

let mutable output: string

function mypanic(mutable t: &testing::T, mutable s_1: string) {
    t.fatal((s_1 + "\n") + output)
}

function assert_equal(mutable t: &testing::T, mutable x: integer, mutable y: integer) {
    if x != y {
        mypanic(t, fmt::sprintf("assertEqual failed got %d, want %d", x, y))
    }
}

export function test_addressed(mutable t: &testing::T) {
    let mutable x = f1_ssa(2, 3)
    output += fmt::sprintln("*x is", *x)
    output += fmt::sprintln("Gratuitously use some stack")
    output += fmt::sprintln("*x is", *x)
    assert_equal(t, *x, 9)
    let mutable w = f3a_ssa(6)
    output += fmt::sprintln("*w is", *w)
    output += fmt::sprintln("Gratuitously use some stack")
    output += fmt::sprintln("*w is", *w)
    assert_equal(t, *w, 6)
    let mutable y = f3b_ssa(12)
    output += fmt::sprintln("*y.(*int) is", *assert_as<&integer>(y))
    output += fmt::sprintln("Gratuitously use some stack")
    output += fmt::sprintln("*y.(*int) is", *assert_as<&integer>(y))
    assert_equal(t, *assert_as<&integer>(y), 12)
    let mutable z = f3c_ssa(8)
    output += fmt::sprintln("*z.(*int) is", *assert_as<&integer>(z))
    output += fmt::sprintln("Gratuitously use some stack")
    output += fmt::sprintln("*z.(*int) is", *assert_as<&integer>(z))
    assert_equal(t, *assert_as<&integer>(z), 8)
    args(t)
    test_autos(t)
}

//x:noinline
function f1_ssa(mutable x: integer, mutable y: integer) -> &integer {
    x = (x * y) + y
    return &x
}

//x:noinline
function f3a_ssa(mutable x: integer) -> &integer {
    return &x
}

//x:noinline
function f3b_ssa(mutable x: integer) -> any {
    return &x
}

//x:noinline
function f3c_ssa(mutable y: integer) -> any {
    let mutable x = y
    return &x
}

export struct V {
    p: &V,
    w: int64,
    x: int64,
}

function args(mutable t: &testing::T) {
    let mutable v = V { p: nil, w: 1, x: 1 }
    let mutable a_1 = V { p: &v, w: 2, x: 2 }
    let mutable b_1 = V { p: &v, w: 0, x: 0 }
    let mutable i = v.args_ssa(a_1, b_1)
    output += fmt::sprintln("i=", i)
    assert_equal(t, (i as integer), 2)
}

//x:noinline
function (mutable v: V).args_ssa(mutable a_1: V, mutable b_1: V) -> int64 {
    if v.w == 0 {
        return v.x
    }
    if v.w == 1 {
        return a_1.x
    }
    if v.w == 2 {
        return b_1.x
    }
    b_1.p.p = &a_1
    return -1
}

function test_autos(mutable t: &testing::T) {
    test(t, 11)
    test(t, 12)
    test(t, 13)
    test(t, 21)
    test(t, 22)
    test(t, 23)
    test(t, 31)
    test(t, 32)
}

function test(mutable t: &testing::T, mutable which: int64) {
    output += fmt::sprintln("test", which)
    let mutable v1 = V { w: 30, x: 3, p: nil }
    let (mutable v2, mutable v3) = v1.autos_ssa(which, 10, 1, 20, 2)
    if which != v2.val() {
        output += fmt::sprintln("Expected which=", which, "got v2.val()=", v2.val())
        mypanic(t, "Failure of expected V value")
    }
    if v2.p.val() != v3.val() {
        output += fmt::sprintln("Expected v2.p.val()=", v2.p.val(), "got v3.val()=", v3.val())
        mypanic(t, "Failure of expected V.p value")
    }
    if which != v3.p.p.p.p.p.p.p.val() {
        output += fmt::sprintln("Expected which=", which, "got v3.p.p.p.p.p.p.p.val()=", v3.p.p.p.p.p.p.p.val())
        mypanic(t, "Failure of expected V.p value")
    }
}

function (mutable v: V).val() -> int64 {
    return v.w + v.x
}

// autos_ssa uses contents of v and parameters w1, w2, x1, x2
// to initialize a bunch of locals, all of which have their
// address taken to force heap allocation, and then based on
// the value of which a pair of those locals are copied in
// various ways to the two results y, and z, which are also
// addressed. Which is expected to be one of 11-13, 21-23, 31, 32,
// and y.val() should be equal to which and y.p.val() should
// be equal to z.val().  Also, x(.p)**8 == x; that is, the
// autos are all linked into a ring.
//
//x:noinline
function (mutable v: V).autos_ssa(mutable which: int64, mutable w1: int64, mutable x1: int64, mutable w2: int64, mutable x2: int64) -> (V, V) {
    let mutable y: V = V {}
    let mutable z: V = V {}
    fill_ssa(v.w, v.x, &v, v.p)
    let mutable a_1: V = V {}
    let mutable b_1: V = V {}
    let mutable c: V = V {}
    let mutable d: V = V {}
    let mutable e: V = V {}
    let mutable f: V = V {}
    let mutable g_1: V = V {}
    let mutable h_1: V = V {}
    fill_ssa(w1, x1, &a_1, &b_1)
    fill_ssa(w1, x2, &b_1, &c)
    fill_ssa(w1, v.x, &c, &d)
    fill_ssa(w2, x1, &d, &e)
    fill_ssa(w2, x2, &e, &f)
    fill_ssa(w2, v.x, &f, &g_1)
    fill_ssa(v.w, x1, &g_1, &h_1)
    fill_ssa(v.w, x2, &h_1, &a_1)
    when which is {
        11 => {
            y = a_1
            z.getsi(&b_1)
        }
        12 => {
            y.gets(&b_1)
            z = c
        }
        13 => {
            y.gets(&c)
            z = d
        }
        21 => {
            y.getsi(&d)
            z.gets(&e)
        }
        22 => {
            y = e
            z = f
        }
        23 => {
            y.gets(&f)
            z.getsi(&g_1)
        }
        31 => {
            y = g_1
            z.gets(&h_1)
        }
        32 => {
            y.getsi(&h_1)
            z = a_1
        }
        _ => {
            panic("")
        }
    }
    return (y, z)
}

// gets is an address-mentioning way of implementing
// structure assignment.
//
//x:noinline
function (mutable to: &V).gets(mutable from: &V) {
    *to = *from
}

// gets is an address-and-interface-mentioning way of
// implementing structure assignment.
//
//x:noinline
function (mutable to: &V).getsi(mutable from: any) {
    *to = *assert_as<&V>(from)
}

// fill_ssa initializes r with V{w:w, x:x, p:p}
//
//x:noinline
function fill_ssa(mutable w: int64, mutable x: int64, mutable r: &V, mutable p: &V) {
    *r = V { w: w, x: x, p: p }
}
