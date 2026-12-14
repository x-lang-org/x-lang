// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test interfaces and methods.

// X 0.0.1 — test/ken/interfun.x
module main

export struct S {
    a: integer,
    b: integer,
}

export interface I1 {
    private function f() -> integer
}

export interface I2 {
    private function g() -> integer
    private function f() -> integer
}

function (this: &S).f() -> integer {
    return this.a
}

function (this: &S).g() -> integer {
    return this.b
}

function main() {
    let mutable i1: I1 = nil
    let mutable i2: I2 = nil
    let mutable g: &S = nil
    let mutable s = &S {}
    s.a = 5
    s.b = 6
    if s.f() != 5 {
        panic(11)
    }
    if s.g() != 6 {
        panic(12)
    }
    i1 = s
    i2 = assert_as<I2>(i1)
    if i1.f() != 5 {
        panic(21)
    }
    if i2.f() != 5 {
        panic(22)
    }
    if i2.g() != 6 {
        panic(23)
    }
    g = assert_as<&S>(i1)
    if g != s {
        panic(31)
    }
    g = assert_as<&S>(i2)
    if g != s {
        panic(32)
    }
}
