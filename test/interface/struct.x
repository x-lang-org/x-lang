// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test interface values containing structures.

// X 0.0.1 — test/interface/struct.x
module main

import os

let mutable fail: integer

function check(b: boolean, msg: string) {
    if not b {
        println("failure in", msg)
        fail += 1
    }
}

export interface I1 {
    function get() -> integer
    function put(_: integer)
}

export struct S1 {
    i: integer,
}

export function (p: S1).get() -> integer {
    return p.i
}

export function (mutable p: S1).put(i: integer) {
    p.i = i
}

function f1() {
    let s = S1 { i: 1 }
    let i: I1 = s
    i.put(2)
    check(i.get() == 1, "f1 i")
    check(s.i == 1, "f1 s")
}

function f2() {
    let mutable s = S1 { i: 1 }
    let i: I1 = &s
    i.put(2)
    check(i.get() == 1, "f2 i")
    check(s.i == 1, "f2 s")
}

function f3() {
    let s = &S1 { i: 1 }
    let i: I1 = s
    i.put(2)
    check(i.get() == 1, "f3 i")
    check(s.i == 1, "f3 s")
}

export struct S2 {
    i: integer,
}

export function (p: &S2).get() -> integer {
    return p.i
}

export function (mutable p: &S2).put(i: integer) {
    p.i = i
}

function f5() {
    let mutable s = S2 { i: 1 }
    let i: I1 = &s
    i.put(2)
    check(i.get() == 2, "f5 i")
    check(s.i == 2, "f5 s")
}

function f6() {
    let s = &S2 { i: 1 }
    let i: I1 = s
    i.put(2)
    check(i.get() == 2, "f6 i")
    check(s.i == 2, "f6 s")
}

export interface I2 {
    function get() -> int64
    function put(_: int64)
}

export struct S3 {
    i: int64,
    j: int64,
    k: int64,
    l: int64,
}

export function (p: S3).get() -> int64 {
    return p.l
}

export function (mutable p: S3).put(i: int64) {
    p.l = i
}

function f7() {
    let s = S3 { i: 1, j: 2, k: 3, l: 4 }
    let i: I2 = s
    i.put(5)
    check(i.get() == 4, "f7 i")
    check(s.l == 4, "f7 s")
}

function f8() {
    let mutable s = S3 { i: 1, j: 2, k: 3, l: 4 }
    let i: I2 = &s
    i.put(5)
    check(i.get() == 4, "f8 i")
    check(s.l == 4, "f8 s")
}

function f9() {
    let s = &S3 { i: 1, j: 2, k: 3, l: 4 }
    let i: I2 = s
    i.put(5)
    check(i.get() == 4, "f9 i")
    check(s.l == 4, "f9 s")
}

export struct S4 {
    i: int64,
    j: int64,
    k: int64,
    l: int64,
}

export function (p: &S4).get() -> int64 {
    return p.l
}

export function (mutable p: &S4).put(i: int64) {
    p.l = i
}

function f11() {
    let mutable s = S4 { i: 1, j: 2, k: 3, l: 4 }
    let i: I2 = &s
    i.put(5)
    check(i.get() == 5, "f11 i")
    check(s.l == 5, "f11 s")
}

function f12() {
    let s = &S4 { i: 1, j: 2, k: 3, l: 4 }
    let i: I2 = s
    i.put(5)
    check(i.get() == 5, "f12 i")
    check(s.l == 5, "f12 s")
}

function main() {
    f1()
    f2()
    f3()
    f5()
    f6()
    f7()
    f8()
    f9()
    f11()
    f12()
    if fail > 0 {
        os::exit(1)
    }
}
