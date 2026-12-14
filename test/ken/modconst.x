// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test integer modulus by constants.

// X 0.0.1 — test/ken/modconst.x
module main

import math.rand

export const COUNT = 1e5

function i64rand() -> int64 {
    loop {
        let mutable a = rand::uint32_val() as int64
        a = (a << 32) | (rand::uint32_val() as int64)
        a >>= rand::intn(64) as uint
        if -a != a {
            return a
        }
    }
    return 0
}

function i64test(a: int64, b: int64, c: int64) {
    let d = a % c
    if d != b {
        println("i64", a, b, c, d)
        panic("fail")
    }
}

function i64run() {
    let mutable a: int64 = 0
    let mutable b: int64 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = i64rand()
            b = a % 1
            i64test(a, b, 1)
            b = a % 2
            i64test(a, b, 2)
            b = a % 3
            i64test(a, b, 3)
            b = a % 4
            i64test(a, b, 4)
            b = a % 5
            i64test(a, b, 5)
            b = a % 6
            i64test(a, b, 6)
            b = a % 7
            i64test(a, b, 7)
            b = a % 8
            i64test(a, b, 8)
            b = a % 10
            i64test(a, b, 10)
            b = a % 16
            i64test(a, b, 16)
            b = a % 20
            i64test(a, b, 20)
            b = a % 32
            i64test(a, b, 32)
            b = a % 60
            i64test(a, b, 60)
            b = a % 64
            i64test(a, b, 64)
            b = a % 128
            i64test(a, b, 128)
            b = a % 256
            i64test(a, b, 256)
            b = a % 16384
            i64test(a, b, 16384)
            b = a % -1
            i64test(a, b, -1)
            b = a % -2
            i64test(a, b, -2)
            b = a % -3
            i64test(a, b, -3)
            b = a % -4
            i64test(a, b, -4)
            b = a % -5
            i64test(a, b, -5)
            b = a % -6
            i64test(a, b, -6)
            b = a % -7
            i64test(a, b, -7)
            b = a % -8
            i64test(a, b, -8)
            b = a % -10
            i64test(a, b, -10)
            b = a % -16
            i64test(a, b, -16)
            b = a % -20
            i64test(a, b, -20)
            b = a % -32
            i64test(a, b, -32)
            b = a % -60
            i64test(a, b, -60)
            b = a % -64
            i64test(a, b, -64)
            b = a % -128
            i64test(a, b, -128)
            b = a % -256
            i64test(a, b, -256)
            b = a % -16384
            i64test(a, b, -16384)
            i += 1
        }
    }
}

function u64rand() -> uint64 {
    let mutable a = rand::uint32_val() as uint64
    a = (a << 32) | (rand::uint32_val() as uint64)
    a >>= rand::intn(64) as uint
    return a
}

function u64test(a: uint64, b: uint64, c: uint64) {
    let d = a % c
    if d != b {
        println("u64", a, b, c, d)
        panic("fail")
    }
}

function u64run() {
    let mutable a: uint64 = 0
    let mutable b: uint64 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = u64rand()
            b = a % 1
            u64test(a, b, 1)
            b = a % 2
            u64test(a, b, 2)
            b = a % 3
            u64test(a, b, 3)
            b = a % 4
            u64test(a, b, 4)
            b = a % 5
            u64test(a, b, 5)
            b = a % 6
            u64test(a, b, 6)
            b = a % 7
            u64test(a, b, 7)
            b = a % 8
            u64test(a, b, 8)
            b = a % 10
            u64test(a, b, 10)
            b = a % 16
            u64test(a, b, 16)
            b = a % 20
            u64test(a, b, 20)
            b = a % 32
            u64test(a, b, 32)
            b = a % 60
            u64test(a, b, 60)
            b = a % 64
            u64test(a, b, 64)
            b = a % 128
            u64test(a, b, 128)
            b = a % 256
            u64test(a, b, 256)
            b = a % 16384
            u64test(a, b, 16384)
            i += 1
        }
    }
}

function i32rand() -> int32 {
    loop {
        let mutable a = rand::uint32_val() as int32
        a >>= rand::intn(32) as uint
        if -a != a {
            return a
        }
    }
    return 0
}

function i32test(a: int32, b: int32, c: int32) {
    let d = a % c
    if d != b {
        println("i32", a, b, c, d)
        panic("fail")
    }
}

function i32run() {
    let mutable a: int32 = 0
    let mutable b: int32 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = i32rand()
            b = a % 1
            i32test(a, b, 1)
            b = a % 2
            i32test(a, b, 2)
            b = a % 3
            i32test(a, b, 3)
            b = a % 4
            i32test(a, b, 4)
            b = a % 5
            i32test(a, b, 5)
            b = a % 6
            i32test(a, b, 6)
            b = a % 7
            i32test(a, b, 7)
            b = a % 8
            i32test(a, b, 8)
            b = a % 10
            i32test(a, b, 10)
            b = a % 16
            i32test(a, b, 16)
            b = a % 20
            i32test(a, b, 20)
            b = a % 32
            i32test(a, b, 32)
            b = a % 60
            i32test(a, b, 60)
            b = a % 64
            i32test(a, b, 64)
            b = a % 128
            i32test(a, b, 128)
            b = a % 256
            i32test(a, b, 256)
            b = a % 16384
            i32test(a, b, 16384)
            b = a % -1
            i32test(a, b, -1)
            b = a % -2
            i32test(a, b, -2)
            b = a % -3
            i32test(a, b, -3)
            b = a % -4
            i32test(a, b, -4)
            b = a % -5
            i32test(a, b, -5)
            b = a % -6
            i32test(a, b, -6)
            b = a % -7
            i32test(a, b, -7)
            b = a % -8
            i32test(a, b, -8)
            b = a % -10
            i32test(a, b, -10)
            b = a % -16
            i32test(a, b, -16)
            b = a % -20
            i32test(a, b, -20)
            b = a % -32
            i32test(a, b, -32)
            b = a % -60
            i32test(a, b, -60)
            b = a % -64
            i32test(a, b, -64)
            b = a % -128
            i32test(a, b, -128)
            b = a % -256
            i32test(a, b, -256)
            i += 1
        }
    }
}

function u32rand() -> uint32 {
    let mutable a = rand::uint32_val() as uint32
    a >>= rand::intn(32) as uint
    return a
}

function u32test(a: uint32, b: uint32, c: uint32) {
    let d = a % c
    if d != b {
        println("u32", a, b, c, d)
        panic("fail")
    }
}

function u32run() {
    let mutable a: uint32 = 0
    let mutable b: uint32 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = u32rand()
            b = a % 1
            u32test(a, b, 1)
            b = a % 2
            u32test(a, b, 2)
            b = a % 3
            u32test(a, b, 3)
            b = a % 4
            u32test(a, b, 4)
            b = a % 5
            u32test(a, b, 5)
            b = a % 6
            u32test(a, b, 6)
            b = a % 7
            u32test(a, b, 7)
            b = a % 8
            u32test(a, b, 8)
            b = a % 10
            u32test(a, b, 10)
            b = a % 16
            u32test(a, b, 16)
            b = a % 20
            u32test(a, b, 20)
            b = a % 32
            u32test(a, b, 32)
            b = a % 60
            u32test(a, b, 60)
            b = a % 64
            u32test(a, b, 64)
            b = a % 128
            u32test(a, b, 128)
            b = a % 256
            u32test(a, b, 256)
            b = a % 16384
            u32test(a, b, 16384)
            i += 1
        }
    }
}

function i16rand() -> int16 {
    loop {
        let mutable a = rand::uint32_val() as int16
        a >>= rand::intn(16) as uint
        if -a != a {
            return a
        }
    }
    return 0
}

function i16test(a: int16, b: int16, c: int16) {
    let d = a % c
    if d != b {
        println("i16", a, b, c, d)
        panic("fail")
    }
}

function i16run() {
    let mutable a: int16 = 0
    let mutable b: int16 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = i16rand()
            b = a % 1
            i16test(a, b, 1)
            b = a % 2
            i16test(a, b, 2)
            b = a % 3
            i16test(a, b, 3)
            b = a % 4
            i16test(a, b, 4)
            b = a % 5
            i16test(a, b, 5)
            b = a % 6
            i16test(a, b, 6)
            b = a % 7
            i16test(a, b, 7)
            b = a % 8
            i16test(a, b, 8)
            b = a % 10
            i16test(a, b, 10)
            b = a % 16
            i16test(a, b, 16)
            b = a % 20
            i16test(a, b, 20)
            b = a % 32
            i16test(a, b, 32)
            b = a % 60
            i16test(a, b, 60)
            b = a % 64
            i16test(a, b, 64)
            b = a % 128
            i16test(a, b, 128)
            b = a % 256
            i16test(a, b, 256)
            b = a % 16384
            i16test(a, b, 16384)
            b = a % -1
            i16test(a, b, -1)
            b = a % -2
            i16test(a, b, -2)
            b = a % -3
            i16test(a, b, -3)
            b = a % -4
            i16test(a, b, -4)
            b = a % -5
            i16test(a, b, -5)
            b = a % -6
            i16test(a, b, -6)
            b = a % -7
            i16test(a, b, -7)
            b = a % -8
            i16test(a, b, -8)
            b = a % -10
            i16test(a, b, -10)
            b = a % -16
            i16test(a, b, -16)
            b = a % -20
            i16test(a, b, -20)
            b = a % -32
            i16test(a, b, -32)
            b = a % -60
            i16test(a, b, -60)
            b = a % -64
            i16test(a, b, -64)
            b = a % -128
            i16test(a, b, -128)
            b = a % -256
            i16test(a, b, -256)
            b = a % -16384
            i16test(a, b, -16384)
            i += 1
        }
    }
}

function u16rand() -> uint16 {
    let mutable a = rand::uint32_val() as uint16
    a >>= rand::intn(16) as uint
    return a
}

function u16test(a: uint16, b: uint16, c: uint16) {
    let d = a % c
    if d != b {
        println("u16", a, b, c, d)
        panic("fail")
    }
}

function u16run() {
    let mutable a: uint16 = 0
    let mutable b: uint16 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = u16rand()
            b = a % 1
            u16test(a, b, 1)
            b = a % 2
            u16test(a, b, 2)
            b = a % 3
            u16test(a, b, 3)
            b = a % 4
            u16test(a, b, 4)
            b = a % 5
            u16test(a, b, 5)
            b = a % 6
            u16test(a, b, 6)
            b = a % 7
            u16test(a, b, 7)
            b = a % 8
            u16test(a, b, 8)
            b = a % 10
            u16test(a, b, 10)
            b = a % 16
            u16test(a, b, 16)
            b = a % 20
            u16test(a, b, 20)
            b = a % 32
            u16test(a, b, 32)
            b = a % 60
            u16test(a, b, 60)
            b = a % 64
            u16test(a, b, 64)
            b = a % 128
            u16test(a, b, 128)
            b = a % 256
            u16test(a, b, 256)
            b = a % 16384
            u16test(a, b, 16384)
            i += 1
        }
    }
}

function i8rand() -> int8 {
    loop {
        let mutable a = rand::uint32_val() as int8
        a >>= rand::intn(8) as uint
        if -a != a {
            return a
        }
    }
    return 0
}

function i8test(a: int8, b: int8, c: int8) {
    let d = a % c
    if d != b {
        println("i8", a, b, c, d)
        panic("fail")
    }
}

function i8run() {
    let mutable a: int8 = 0
    let mutable b: int8 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = i8rand()
            b = a % 1
            i8test(a, b, 1)
            b = a % 2
            i8test(a, b, 2)
            b = a % 3
            i8test(a, b, 3)
            b = a % 4
            i8test(a, b, 4)
            b = a % 5
            i8test(a, b, 5)
            b = a % 6
            i8test(a, b, 6)
            b = a % 7
            i8test(a, b, 7)
            b = a % 8
            i8test(a, b, 8)
            b = a % 10
            i8test(a, b, 10)
            b = a % 8
            i8test(a, b, 8)
            b = a % 20
            i8test(a, b, 20)
            b = a % 32
            i8test(a, b, 32)
            b = a % 60
            i8test(a, b, 60)
            b = a % 64
            i8test(a, b, 64)
            b = a % 127
            i8test(a, b, 127)
            b = a % -1
            i8test(a, b, -1)
            b = a % -2
            i8test(a, b, -2)
            b = a % -3
            i8test(a, b, -3)
            b = a % -4
            i8test(a, b, -4)
            b = a % -5
            i8test(a, b, -5)
            b = a % -6
            i8test(a, b, -6)
            b = a % -7
            i8test(a, b, -7)
            b = a % -8
            i8test(a, b, -8)
            b = a % -10
            i8test(a, b, -10)
            b = a % -8
            i8test(a, b, -8)
            b = a % -20
            i8test(a, b, -20)
            b = a % -32
            i8test(a, b, -32)
            b = a % -60
            i8test(a, b, -60)
            b = a % -64
            i8test(a, b, -64)
            b = a % -128
            i8test(a, b, -128)
            b = a % -101
            i8test(a, b, -101)
            i += 1
        }
    }
}

function u8rand() -> uint8 {
    let mutable a = rand::uint32_val() as uint8
    a >>= rand::intn(8) as uint
    return a
}

function u8test(a: uint8, b: uint8, c: uint8) {
    let d = a % c
    if d != b {
        println("u8", a, b, c, d)
        panic("fail")
    }
}

function u8run() {
    let mutable a: uint8 = 0
    let mutable b: uint8 = 0
    {
        let mutable i = 0
        while i < COUNT {
            a = u8rand()
            b = a % 1
            u8test(a, b, 1)
            b = a % 2
            u8test(a, b, 2)
            b = a % 3
            u8test(a, b, 3)
            b = a % 4
            u8test(a, b, 4)
            b = a % 5
            u8test(a, b, 5)
            b = a % 6
            u8test(a, b, 6)
            b = a % 7
            u8test(a, b, 7)
            b = a % 8
            u8test(a, b, 8)
            b = a % 10
            u8test(a, b, 10)
            b = a % 8
            u8test(a, b, 8)
            b = a % 20
            u8test(a, b, 20)
            b = a % 32
            u8test(a, b, 32)
            b = a % 60
            u8test(a, b, 60)
            b = a % 64
            u8test(a, b, 64)
            b = a % 127
            u8test(a, b, 127)
            i += 1
        }
    }
}

function main() {
    xtest()
    i64run()
    u64run()
    i32run()
    u32run()
    i16run()
    u16run()
    i8run()
    u8run()
}

function xtest() {
}
