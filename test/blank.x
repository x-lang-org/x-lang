// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test behavior of the blank identifier (_).

// X 0.0.1 — test/blank.x
module main

import os
import unsafe
import fmt as _

let mutable call: string

export struct T {
    _integer: integer,
    _integer_1: integer,
    _integer_2: integer,
}

function (T)._() {
}

function (T)._() {
}

export struct U {
    _pad0: struct { a: integer, b: integer, c: integer },
}

const C0 = 0

const C4 = 4

let ints = ["1", "2", "3"]

function f() -> (integer, integer) {
    call += "f"
    return (1, 2)
}

function g() -> (float, float) {
    call += "g"
    return (3, 4)
}

function h(_: integer, _: float) {
}

function i() -> integer {
    call += "i"
    return 23
}

function main() {
    if call != "i" {
        panic("init did not run")
    }
    call = ""
    (_, _) = f()
    let (mutable a, _) = f()
    if a != 1 {
        panic(a)
    }
    let (mutable b, _) = g()
    if b != 3 {
        panic(b)
    }
    (_, a) = f()
    if a != 2 {
        panic(a)
    }
    (_, b) = g()
    if b != 4 {
        panic(b)
    }
    _ = i()
    if call != "ffgfgi" {
        panic(call)
    }
    if C4 != 4 {
        panic(C4)
    }
    let mutable out = ""
    for s in ints {
        out += s
    }
    if out != "123" {
        panic(out)
    }
    let mutable sum = 0
    for s in 0..<ints.length() {
        sum += s
    }
    if sum != 3 {
        panic(sum)
    }
    if os::getenv("GOSSAINTERP") == "" {
        struct T1 {
            x: integer,
            y: integer,
            z: integer,
        }
        let t1 = *((&T1 { x: 1, y: 2, z: 3 }) as unsafe::Pointer as &T)
        let t2 = *((&T1 { x: 4, y: 5, z: 6 }) as unsafe::Pointer as &T)
        if t1 != t2 {
            panic("T{} != T{}")
        }
        let mutable u1: any = nil
        let mutable u2: any = nil
        u1 = *((&T1 { x: 1, y: 2, z: 3 }) as unsafe::Pointer as &U)
        u2 = *((&T1 { x: 4, y: 5, z: 6 }) as unsafe::Pointer as &U)
        if u1 != u2 {
            panic("U{} != U{}")
        }
    }
    h(a, b)
    m()
}

export interface I {
    function m(_: integer, y: integer)
}

export struct TI {}

export function (TI).m(x: integer, y: integer) {
    if x != y {
        println("invalid M call:", x, y)
        panic("bad M")
    }
}

let fp = function(_: integer, y: integer) {
}

function init() {
    fp = fp1
}

function fp1(x: integer, y: integer) {
    if x != y {
        println("invalid fp1 call:", x, y)
        panic("bad fp1")
    }
}

function m() {
    let mutable i: I = nil
    i = TI {}
    i.m(1, 1)
    i.m(2, 2)
    fp(1, 1)
    fp(2, 2)
}

type _ = integer

function _() {
    panic("oops")
}

function ff() {
    1
}
