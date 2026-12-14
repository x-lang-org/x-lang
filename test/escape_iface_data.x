// errorcheck -0 -d=escapedebug=1
// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the data word used for interface conversions
// that might otherwise allocate.

// X 0.0.1 — test/escape_iface_data.x
module dataword

let mutable sink: any

function string1() {
    sink = "abc"
}

function string2() {
    let v = "abc"
    sink = v
}

function string3() {
    sink = ""
}

function string4() {
    let v = ""
    sink = v
}

function string5() {
    let a: any = "abc"
    _ = a
}

function string6() {
    let mutable a: any = nil
    let v = "abc"
    a = v
    _ = a
}

// string7 can be inlined.
function string7(v: string) {
    sink = v
}

function string8() {
    let v0 = "abc"
    let v = v0
    string7(v)
}

function string9() {
    let v0 = "abc"
    let v = v0
    let f = function() {
        string7(v)
    }
    f()
}

function string10() {
    let v0 = "abc"
    let v = v0
    let f = function() {
        let f2 = function() {
            string7(v)
        }
        f2()
    }
    f()
}

function string11() {
    let v0 = "abc"
    let v = v0
    defer function() {
        string7(v)
    }()
}

function integer1() {
    sink = 42
}

function integer2() {
    let v = 42
    sink = v
}

function integer3() {
    sink = 0
}

function integer4a() {
    let v = 0
    sink = v
}

function integer4b() {
    let v = 0 as uint8
    sink = v
}

function integer5() {
    let a: any = 42
    _ = a
}

function integer6() {
    let mutable a: any = nil
    let v = 42
    a = v
    _ = a
}

function integer7(v: integer) {
    sink = v
}

export interface M {
    function m()
}

export type MyInt = integer

export function (m: MyInt).m() {
}

function escapes(m: M) {
    sink = m
}

function named1a() {
    sink = 42 as MyInt
}

function named1b() {
    escapes(42 as MyInt)
}

function named2a() {
    let v = 0 as MyInt
    sink = v
}

function named2b() {
    let v = 42 as MyInt
    escapes(v)
}

function named2c() {
    let v = 42
    sink = v as MyInt
}

function named2d() {
    let v = 42
    escapes(v as MyInt)
}

function named3a() {
    sink = 42 as MyInt
}

function named3b() {
    escapes(0 as MyInt)
}

function named4a() {
    let v = 0 as MyInt
    sink = v
}

function named4b() {
    let v = 0 as MyInt
    escapes(v)
}

function named4c() {
    let v = 0
    sink = v as MyInt
}

function named4d() {
    let v = 0
    escapes(v as MyInt)
}

function named5() {
    let a: any = 42 as MyInt
    _ = a
}

function named6() {
    let mutable a: any = nil
    let v = 42 as MyInt
    a = v
    _ = a
}

function named7a(v: MyInt) {
    sink = v
}

function named7b(v: MyInt) {
    escapes(v)
}

export struct S {
    a: int64,
    b: int64,
}

function struct1() {
    sink = S { a: 1, b: 1 }
}

function struct2() {
    let v = S { a: 1, b: 1 }
    sink = v
}

function struct3() {
    sink = S {}
}

function struct4() {
    let v = S {}
    sink = v
}

function struct5() {
    let a: any = S { a: 1, b: 1 }
    _ = a
}

function struct6() {
    let mutable a: any = nil
    let v = S { a: 1, b: 1 }
    a = v
    _ = a
}

function struct7(v: S) {
    sink = v
}

function empty_struct1() {
    sink = struct {}
}

function empty_struct2() {
    let v = struct {}
    sink = v
}

function empty_struct3(v: struct {}) {
    sink = v
}

export function printf(format: string, args: [any]...) {
    for arg in args {
        sink = arg
    }
}

let enabled = true

function debugf(format: string, args: [any]...) {
    if enabled {
        printf(format, args...)
    }
}

//x:noinline
function debugf2(format: string, args: [any]...) {
    if enabled {
        printf(format, args...)
    }
}

function f1() {
    let v = 1000
    debugf("hello %d", v)
}

function f2() {
    let v = 1000
    debugf2("hello %d", v)
}

//x:noinline
function f3(i: integer) {
    debugf("hello %d", i)
}

function f4() {
    f3(1000)
}
