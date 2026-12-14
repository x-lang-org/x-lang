// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/noextend.x
module codegen

import math.bits

let mutable sval64: [int64; 8]

let mutable sval32: [int32; 8]

let mutable sval16: [int16; 8]

let mutable sval8: [int8; 8]

let mutable val64: [uint64; 8]

let mutable val32: [uint32; 8]

let mutable val16: [uint16; 8]

let mutable val8: [uint8; 8]

function set16(x8: int8, u8: &uint8, y8: int8, z8: uint8) {
    val16[0] = (*u8) as uint16
    sval16[1] = 255 & ((x8 + y8) as int16)
    val16[1] = 255 & ((*u8 + z8) as uint16)
}

function shiftidx(u8: &uint8, x16: &int16, u16: &uint16) {
    val16[0] = sval16[*u8 >> 2] as uint16
    sval16[1] = val16[*x16 >> 1] as int16
    val16[1] = sval16[*u16 >> 2] as uint16
}

function setnox(x8: int8, u8: &uint8, y8: &int8, z8: &uint8, x16: &int16, u16: &uint16, x32: &int32, u32: &uint32) {
    val16[0] = (*u8) as uint16
    sval16[1] = 255 & ((x8 + *y8) as int16)
    val16[1] = 255 & ((*u8 + *z8) as uint16)
    sval32[1] = (*x16) as int32
    val32[0] = (*u8) as uint32
    val32[1] = (*u16) as uint32
    sval64[1] = (*x16) as int64
    sval64[2] = (*x32) as int64
    val64[0] = (*u8) as uint64
    val64[1] = (*u16) as uint64
    val64[2] = (*u32) as uint64
}

function cmp16(u8: &uint8, x32: &int32, u32: &uint32, x64: &int64, u64: &uint64) -> boolean {
    if (*u8) as uint16 == val16[0] {
        return true
    }
    if (*u32 >> 16) as uint16 == val16[0] {
        return true
    }
    if (*u64 >> 48) as uint16 == val16[0] {
        return true
    }
    if (*x32) as int16 == sval16[0] {
        return true
    }
    if (*u32) as uint16 == val16[0] {
        return true
    }
    if (*x64) as int16 == sval16[0] {
        return true
    }
    if (*u64) as uint16 == val16[0] {
        return true
    }
    return false
}

function cmp32(u8: &uint8, x16: &int16, u16: &uint16, x64: &int64, u64: &uint64) -> boolean {
    if (*u8) as uint32 == val32[0] {
        return true
    }
    if (*x16) as int32 == sval32[0] {
        return true
    }
    if (*u16) as uint32 == val32[0] {
        return true
    }
    if (*x64) as int32 == sval32[0] {
        return true
    }
    if (*u64) as uint32 == val32[0] {
        return true
    }
    return false
}

function cmp64(u8: &uint8, x16: &int16, u16: &uint16, x32: &int32, u32: &uint32) -> boolean {
    if (*u8) as uint64 == val64[0] {
        return true
    }
    if (*x16) as int64 == sval64[0] {
        return true
    }
    if (*u16) as uint64 == val64[0] {
        return true
    }
    if (*x32) as int64 == sval64[0] {
        return true
    }
    if (*u32) as uint64 == val64[0] {
        return true
    }
    return false
}

function no_unsign_ext(t1: uint32, t2: uint32, t3: uint32, t4: uint32, k: int64) -> uint64 {
    let mutable ret: uint64 = 0
    ret += bits::rotate_left32(t1, 7) as uint64
    ret *= (t1 * t2) as uint64
    ret += (-t1 * t3) as uint64
    ret += (t1 / t4) as uint64
    ret += (t2 % t3) as uint64
    ret += (t1 - t2 * t3) as uint64
    ret += (t3 * t4 + t2) as uint64
    ret += bits::reverse_bytes32(t1) as uint64
    ret += bits::reverse32(t1) as uint64
    ret += bits::leading_zeros32(t1) as uint64
    ret += (((t1 & 0xff00ff00) >> 8) | ((t1 & 0x00ff00ff) << 8)) as uint64
    ret += ((t1 << 25) | (t2 >> 7)) as uint64
    return ret
}

function no_sign_ext(x: integer) -> int64 {
    let t1 = x as int32
    let mutable ret: int64 = 0
    ret += (t1 & 1) as int64
    ret += (x & 0x7fffffff) as int32 as int64
    ret += (x & 0x7fff) as int16 as int64
    ret += (x & 0x7f) as int8 as int64
    return ret
}

function should_sign_ext(x: integer) -> int64 {
    let t1 = x as int32
    let mutable ret: int64 = 0
    ret += (t1 & -1) as int64
    ret += (x & 0x80000000) as int32 as int64
    ret += (x & 0x1100000011111111) as int32 as int64
    ret += (x & 0x1100000000001111) as int16 as int64
    ret += (x & 0x1100000000000011) as int8 as int64
    return ret
}

function no_intermediate_extension(a: uint32, b: uint32, c: uint32) -> uint32 {
    return a * b * 9 + c
}
