// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/bitfield.x
module codegen

function extr1(x: uint64, x2: uint64) -> uint64 {
    return (x << 7) + (x2 >> 57)
}

function extr2(x: uint64, x2: uint64) -> uint64 {
    return (x << 7) | (x2 >> 57)
}

function extr3(x: uint64, x2: uint64) -> uint64 {
    return (x << 7) ^ (x2 >> 57)
}

function extr4(x: uint32, x2: uint32) -> uint32 {
    return (x << 7) + (x2 >> 25)
}

function extr5(x: uint32, x2: uint32) -> uint32 {
    return (x << 7) | (x2 >> 25)
}

function extr6(x: uint32, x2: uint32) -> uint32 {
    return (x << 7) ^ (x2 >> 25)
}

// check 32-bit shift masking
function mask32(x: uint32) -> uint32 {
    return (x << 29) >> 29
}

// check 16-bit shift masking
function mask16(x: uint16) -> uint16 {
    return (x << 14) >> 14
}

// check 8-bit shift masking
function mask8(x: uint8) -> uint8 {
    return (x << 7) >> 7
}

function maskshift(x: uint64) -> uint64 {
    return ((x << 5) & (0xfff << 5)) >> 5
}

// bitfield ops
// bfi
function bfi1(x: uint64, y: uint64) -> uint64 {
    return ((x & 0xfff) << 4) | (y & 0xffffffffffff000f)
}

function bfi2(x: uint64, y: uint64) -> uint64 {
    return ((x << 24) >> 12) | (y & 0xfff0000000000fff)
}

// bfxil
function bfxil1(x: uint64, y: uint64) -> uint64 {
    return ((x >> 5) & 0xfff) | (y & 0xfffffffffffff000)
}

function bfxil2(x: uint64, y: uint64) -> uint64 {
    return ((x << 12) >> 24) | (y & 0xffffff0000000000)
}

// sbfiz
// merge shifts into sbfiz: (x << lc) >> rc && lc > rc.
function sbfiz1(x: int64) -> int64 {
    return (x << 4) >> 3
}

// merge shift and sign-extension into sbfiz.
function sbfiz2(x: int32) -> int64 {
    return (x << 3) as int64
}

function sbfiz3(x: int16) -> int64 {
    return (x << 3) as int64
}

function sbfiz4(x: int8) -> int64 {
    return (x << 3) as int64
}

// sbfiz combinations.
// merge shift with sbfiz into sbfiz.
function sbfiz5(x: int32) -> int32 {
    return (x << 4) >> 3
}

function sbfiz6(x: int16) -> int64 {
    return ((x + 1) as int64) << 3
}

function sbfiz7(x: int8) -> int64 {
    return ((x + 1) as int64) << 62
}

function sbfiz8(x: int32) -> int64 {
    return ((x + 1) as int64) << 40
}

// sbfx
// merge shifts into sbfx: (x << lc) >> rc && lc <= rc.
function sbfx1(x: int64) -> int64 {
    return (x << 3) >> 4
}

function sbfx2(x: int64) -> int64 {
    return (x << 60) >> 60
}

// merge shift and sign-extension into sbfx.
function sbfx3(x: int32) -> int64 {
    return (x as int64) >> 3
}

function sbfx4(x: int16) -> int64 {
    return (x as int64) >> 3
}

function sbfx5(x: int8) -> int64 {
    return (x as int64) >> 3
}

function sbfx6(x: int32) -> int64 {
    return (x >> 30) as int64
}

function sbfx7(x: int16) -> int64 {
    return (x >> 10) as int64
}

function sbfx8(x: int8) -> int64 {
    return (x >> 5) as int64
}

// sbfx combinations.
// merge shifts with sbfiz into sbfx.
function sbfx9(x: int32) -> int32 {
    return (x << 3) >> 4
}

// merge sbfx and sign-extension into sbfx.
function sbfx10(x: int32) -> int64 {
    let c = x + 5
    return (c >> 20) as int64
}

// ubfiz
// merge shifts into ubfiz: (x<<lc)>>rc && lc>rc
function ubfiz1(x: uint64) -> uint64 {
    return (x << 4) >> 3
}

// merge shift and zero-extension into ubfiz.
function ubfiz2(x: uint32) -> uint64 {
    return ((x + 1) as uint64) << 3
}

function ubfiz3(x: uint16) -> uint64 {
    return ((x + 1) as uint64) << 3
}

function ubfiz4(x: uint8) -> uint64 {
    return ((x + 1) as uint64) << 3
}

function ubfiz5(x: uint8) -> uint64 {
    return (x as uint64) << 60
}

function ubfiz6(x: uint32) -> uint64 {
    return (x << 30) as uint64
}

function ubfiz7(x: uint16) -> uint64 {
    return (x << 10) as uint64
}

function ubfiz8(x: uint8) -> uint64 {
    return (x << 7) as uint64
}

// merge ANDconst into ubfiz.
function ubfiz9(x: uint64) -> uint64 {
    return (x & 0xfff) << 3
}

function ubfiz10(x: uint64) -> uint64 {
    return (x << 4) & 0xfff0
}

// ubfiz combinations
function ubfiz11(x: uint32) -> uint32 {
    return (x << 4) >> 3
}

function ubfiz12(x: uint64) -> uint64 {
    return ((x & 0xfffff) << 4) >> 3
}

function ubfiz13(x: uint64) -> uint64 {
    return ((x << 3) & 0xffff) << 2
}

function ubfiz14(x: uint64) -> uint64 {
    return ((x << 5) & (0xfff << 5)) << 2
}

// ubfx
// merge shifts into ubfx: (x<<lc)>>rc && lc<rc
function ubfx1(x: uint64) -> uint64 {
    return (x << 1) >> 2
}

// merge shift and zero-extension into ubfx.
function ubfx2(x: uint32) -> uint64 {
    return (x >> 15) as uint64
}

function ubfx3(x: uint16) -> uint64 {
    return (x >> 9) as uint64
}

function ubfx4(x: uint8) -> uint64 {
    return (x >> 3) as uint64
}

function ubfx5(x: uint32) -> uint64 {
    return (x as uint64) >> 30
}

function ubfx6(x: uint16) -> uint64 {
    return (x as uint64) >> 10
}

function ubfx7(x: uint8) -> uint64 {
    return (x as uint64) >> 3
}

// merge ANDconst into ubfx.
function ubfx8(x: uint64) -> uint64 {
    return (x >> 25) & 1023
}

function ubfx9(x: uint64) -> uint64 {
    return (x & 0x0ff0) >> 4
}

// ubfx combinations.
function ubfx10(x: uint32) -> uint32 {
    return (x << 1) >> 2
}

function ubfx11(x: uint64) -> uint64 {
    return ((x << 1) >> 2) & 0xfff
}

function ubfx12(x: uint64) -> uint64 {
    return ((x >> 3) & 0xfff) >> 1
}

function ubfx13(x: uint64) -> uint64 {
    return ((x >> 2) << 5) >> 8
}

function ubfx14(x: uint64) -> uint64 {
    return ((x & 0xfffff) << 3) >> 4
}

// merge ubfx and zero-extension into ubfx.
function ubfx15(x: uint64) -> boolean {
    let midr = x + 10
    let part_num = ((midr >> 4) & 0xfff) as uint16
    if part_num == 0xd0c {
        return true
    }
    return false
}

// merge ANDconst and ubfx into ubfx
function ubfx16(x: uint64) -> uint64 {
    return (((x >> 3) & 0xfff) >> 1) & 0x3f
}

// Check that we don't emit comparisons for constant shifts.
//x:nosplit
function shift_no_cmp(x: integer) -> integer {
    return x << 17
}

function rev16(c: uint64) -> (uint64, uint64, uint64) {
    let b1 = ((c & 0xff00ff00ff00ff00) >> 8) | ((c & 0x00ff00ff00ff00ff) << 8)
    let b2 = ((c & 0xff00ff00ff00ff00) >> 8) + ((c & 0x00ff00ff00ff00ff) << 8)
    let b3 = ((c & 0xff00ff00ff00ff00) >> 8) ^ ((c & 0x00ff00ff00ff00ff) << 8)
    return (b1, b2, b3)
}

function rev16w(c: uint32) -> (uint32, uint32, uint32) {
    let b1 = ((c & 0xff00ff00) >> 8) | ((c & 0x00ff00ff) << 8)
    let b2 = ((c & 0xff00ff00) >> 8) + ((c & 0x00ff00ff) << 8)
    let b3 = ((c & 0xff00ff00) >> 8) ^ ((c & 0x00ff00ff) << 8)
    return (b1, b2, b3)
}

function shift(x: uint32, y: uint16, z: uint8) -> uint64 {
    let a = (x as uint64) >> 32
    let b = (y as uint64) >> 16
    let c = (z as uint64) >> 8
    return a + b + c
}
