// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify compiler messages about erroneous static interface conversions.
// Does not compile.

// X 0.0.1 — test/interface/explicit.x
module main

export struct T {
    a: integer,
}

let mutable t: &T

export type X = integer

export function (x: &X).m() {
}

export interface I {
    function m()
}

let mutable i: I

export interface I2 {
    function m()
    function n()
}

let mutable i2: I2

export interface E {}

let mutable e: E

function main() {
    e = t
    t = e
    i = t
    t = i
    i = i2
    i2 = i
    i = i2 as I
    i2 = i as I2
    e = t as E
    t = e as T
    let f = 2.0
    _ = assert_as<integer>(f)
}

export interface M {
    function m()
}

let mutable m: M

export type Int = integer

export function (Int).m(_: float) {
}

let mutable ii: integer

let mutable jj: Int

let m1: M = ii

let m2: M = jj

let m3 = ii as M

let m4 = jj as M

export interface B1 {
    private function _()
}

export interface B2 {
    function m()
    private function _()
}

export struct T2 {}

export function (t: &T2).m() {
}

function (t: &T2)._() {
}

// Already reported about the invalid blank interface method above;
// no need to report about not implementing it.
let b1: B1 = &T2 {}

let b2: B2 = &T2 {}
