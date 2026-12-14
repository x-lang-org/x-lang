// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug296.x
module main

export interface I {
    private function m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte)
}

export type Int8 = int8

function (x: Int8).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Int8", x as int64, 0x01, a, b, c, d, e, f, g, h)
}

export type Uint8 = uint8

function (x: Uint8).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Uint8", x as int64, 0x01, a, b, c, d, e, f, g, h)
}

export type Int16 = int16

function (x: Int16).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Int16", x as int64, 0x0102, a, b, c, d, e, f, g, h)
}

export type Uint16 = uint16

function (x: Uint16).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Uint16", x as int64, 0x0102, a, b, c, d, e, f, g, h)
}

export type Int32 = int32

function (x: Int32).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Int32", x as int64, 0x01020304, a, b, c, d, e, f, g, h)
}

export type Uint32 = uint32

function (x: Uint32).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Uint32", x as int64, 0x01020304, a, b, c, d, e, f, g, h)
}

export type Int64 = int64

function (x: Int64).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Int64", x as int64, 0x0102030405060708, a, b, c, d, e, f, g, h)
}

export type Uint64 = uint64

function (x: Uint64).m(a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    check("Uint64", x as int64, 0x0102030405060708, a, b, c, d, e, f, g, h)
}

let test: [I] = [
    0x01 as Int8, 0x01 as Uint8, 0x0102 as Int16, 0x0102 as Uint16, 0x01020304 as Int32,
    0x01020304 as Uint32, 0x0102030405060708 as Int64, 0x0102030405060708 as Uint64
]

function main() {
    for t in test {
        t.m(0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17)
    }
}

let bug = false

function check(desc: string, have: int64, want: int64, a: byte, b: byte, c: byte, d: byte, e: byte, f: byte, g: byte, h: byte) {
    if have != want or a != 0x10 or b != 0x11 or c != 0x12 or d != 0x13 or e != 0x14 or f != 0x15 or g != 0x16 or h != 0x17 {
        if not bug {
            bug = true
            println("BUG")
        }
        println(desc, "check", have, want, a, b, c, d, e, f, g, h)
    }
}
