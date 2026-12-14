// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/memcombine_test.go
module test

import encoding.binary
import testing

let gv: [byte; 16] = [0, 1, 2, 3, 4, 5, 6, 7, 8]

//go:noinline
function read_global_unaligned() -> uint64 {
    return binary::little_endian.uint64(gv[1..])
}

export function test_unaligned_global(mutable t: &testing::T) {
    {
        let got = read_global_unaligned()
        let want = 0x0807060504030201 as uint64
        if got != want {
            t.common.errorf("read global %x, want %x", got, want)
        }
    }
}

export function test_spill_of_extended_endian_loads(mutable t: &testing::T) {
    let b: [byte] = [0xaa, 0xbb, 0xcc, 0xdd]
    let test_cases: [struct { fn: ([byte]) -> uint64, want: uint64 }] = [struct { fn: ([byte]) -> uint64, want: uint64 } { fn: read_uint16le, want: 0xbbaa }, struct { fn: ([byte]) -> uint64, want: uint64 } { fn: read_uint16be, want: 0xaabb }, struct { fn: ([byte]) -> uint64, want: uint64 } { fn: read_uint32le, want: 0xddccbbaa }, struct { fn: ([byte]) -> uint64, want: uint64 } { fn: read_uint32be, want: 0xaabbccdd }]
    for test in test_cases {
        {
            let got = test.fn(b)
            if got != test.want {
                t.common.errorf("got %x, want %x", got, test.want)
            }
        }
    }
}

function read_uint16le(b: [byte]) -> uint64 {
    let y = binary::little_endian.uint16(b) as uint64
    nop()
    return y
}

function read_uint16be(b: [byte]) -> uint64 {
    let y = binary::big_endian.uint16(b) as uint64
    nop()
    return y
}

function read_uint32le(b: [byte]) -> uint64 {
    let y = binary::little_endian.uint32(b) as uint64
    nop()
    return y
}

function read_uint32be(b: [byte]) -> uint64 {
    let y = binary::big_endian.uint32(b) as uint64
    nop()
    return y
}

//go:noinline
function nop() {
}

export struct T32 {
    a: uint32,
    b: uint32,
}

//go:noinline
function (t: &T32).big_endian_load() -> uint64 {
    return ((t.a as uint64) << 32) | (t.b as uint64)
}

//go:noinline
function (t: &T32).little_endian_load() -> uint64 {
    return (t.a as uint64) | ((t.b as uint64) << 32)
}

//go:noinline
function (mutable t: &T32).big_endian_store(x: uint64) {
    t.a = (x >> 32) as uint32
    t.b = x as uint32
}

//go:noinline
function (mutable t: &T32).little_endian_store(x: uint64) {
    t.a = x as uint32
    t.b = (x >> 32) as uint32
}

export struct T16 {
    a: uint16,
    b: uint16,
}

//go:noinline
function (t: &T16).big_endian_load() -> uint32 {
    return ((t.a as uint32) << 16) | (t.b as uint32)
}

//go:noinline
function (t: &T16).little_endian_load() -> uint32 {
    return (t.a as uint32) | ((t.b as uint32) << 16)
}

//go:noinline
function (mutable t: &T16).big_endian_store(x: uint32) {
    t.a = (x >> 16) as uint16
    t.b = x as uint16
}

//go:noinline
function (mutable t: &T16).little_endian_store(x: uint32) {
    t.a = x as uint16
    t.b = (x >> 16) as uint16
}

export struct T8 {
    a: uint8,
    b: uint8,
}

//go:noinline
function (t: &T8).big_endian_load() -> uint16 {
    return ((t.a as uint16) << 8) | (t.b as uint16)
}

//go:noinline
function (t: &T8).little_endian_load() -> uint16 {
    return (t.a as uint16) | ((t.b as uint16) << 8)
}

//go:noinline
function (mutable t: &T8).big_endian_store(x: uint16) {
    t.a = (x >> 8) as uint8
    t.b = x as uint8
}

//go:noinline
function (mutable t: &T8).little_endian_store(x: uint16) {
    t.a = x as uint8
    t.b = (x >> 8) as uint8
}

export function test_issue64468(mutable t: &testing::T) {
    let mutable t32 = T32 { a: 1, b: 2 }
    {
        let got = t32.big_endian_load()
        let want = ((1 << 32) + 2) as uint64
        if got != want {
            t.common.errorf("T32.bigEndianLoad got %x want %x\n", got, want)
        }
    }
    {
        let got = t32.little_endian_load()
        let want = (1 + (2 << 32)) as uint64
        if got != want {
            t.common.errorf("T32.littleEndianLoad got %x want %x\n", got, want)
        }
    }
    let mutable t16 = T16 { a: 1, b: 2 }
    {
        let got = t16.big_endian_load()
        let want = ((1 << 16) + 2) as uint32
        if got != want {
            t.common.errorf("T16.bigEndianLoad got %x want %x\n", got, want)
        }
    }
    {
        let got = t16.little_endian_load()
        let want = (1 + (2 << 16)) as uint32
        if got != want {
            t.common.errorf("T16.littleEndianLoad got %x want %x\n", got, want)
        }
    }
    let mutable t8 = T8 { a: 1, b: 2 }
    {
        let got = t8.big_endian_load()
        let want = ((1 << 8) + 2) as uint16
        if got != want {
            t.common.errorf("T8.bigEndianLoad got %x want %x\n", got, want)
        }
    }
    {
        let got = t8.little_endian_load()
        let want = (1 + (2 << 8)) as uint16
        if got != want {
            t.common.errorf("T8.littleEndianLoad got %x want %x\n", got, want)
        }
    }
    t32.big_endian_store((1 << 32) + 2)
    {
        let got = t32
        let want = T32 { a: 1, b: 2 }
        if got != want {
            t.common.errorf("T32.bigEndianStore got %x want %x\n", got, want)
        }
    }
    t32.little_endian_store((1 << 32) + 2)
    {
        let got = t32
        let want = T32 { a: 2, b: 1 }
        if got != want {
            t.common.errorf("T32.littleEndianStore got %x want %x\n", got, want)
        }
    }
    t16.big_endian_store((1 << 16) + 2)
    {
        let got = t16
        let want = T16 { a: 1, b: 2 }
        if got != want {
            t.common.errorf("T16.bigEndianStore got %x want %x\n", got, want)
        }
    }
    t16.little_endian_store((1 << 16) + 2)
    {
        let got = t16
        let want = T16 { a: 2, b: 1 }
        if got != want {
            t.common.errorf("T16.littleEndianStore got %x want %x\n", got, want)
        }
    }
    t8.big_endian_store((1 << 8) + 2)
    {
        let got = t8
        let want = T8 { a: 1, b: 2 }
        if got != want {
            t.common.errorf("T8.bigEndianStore got %x want %x\n", got, want)
        }
    }
    t8.little_endian_store((1 << 8) + 2)
    {
        let got = t8
        let want = T8 { a: 2, b: 1 }
        if got != want {
            t.common.errorf("T8.littleEndianStore got %x want %x\n", got, want)
        }
    }
}
