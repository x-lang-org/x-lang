// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test big vs. small, pointer vs. value interface methods.

// X 0.0.1 — test/interface/bigdata.x
module main

export interface I {
    function m() -> int64
}

export struct BigPtr {
    a: int64,
    b: int64,
    c: int64,
    d: int64,
}

export function (z: &BigPtr).m() -> int64 {
    return z.a + z.b + z.c + z.d
}

export struct SmallPtr {
    a: int32,
}

export function (z: &SmallPtr).m() -> int64 {
    return z.a as int64
}

export type IntPtr = int32

export function (z: &IntPtr).m() -> int64 {
    return (*z) as int64
}

let mutable bad: boolean

function test(name: string, i: I) {
    let m = i.m()
    if m != 12345 {
        println(name, m)
        bad = true
    }
}

function ptrs() {
    let mutable bigptr = BigPtr { a: 10000, b: 2000, c: 300, d: 45 }
    let mutable smallptr = SmallPtr { a: 12345 }
    let mutable intptr: IntPtr = 12345
    test("&bigptr", &bigptr)
    test("&smallptr", &smallptr)
    test("&intptr", &intptr)
}

export struct Big {
    a: int64,
    b: int64,
    c: int64,
    d: int64,
}

export function (z: Big).m() -> int64 {
    return z.a + z.b + z.c + z.d
}

export struct Small {
    a: int32,
}

export function (z: Small).m() -> int64 {
    return z.a as int64
}

export type Int = int32

export function (z: Int).m() -> int64 {
    return z as int64
}

function nonptrs() {
    let mutable big = Big { a: 10000, b: 2000, c: 300, d: 45 }
    let mutable small = Small { a: 12345 }
    let mutable int_val: Int = 12345
    test("big", big)
    test("&big", &big)
    test("small", small)
    test("&small", &small)
    test("int", int_val)
    test("&int", &int_val)
}

function main() {
    ptrs()
    nonptrs()
    if bad {
        println("BUG: interface4")
    }
}
