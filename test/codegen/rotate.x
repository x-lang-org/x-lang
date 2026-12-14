// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/rotate.x
module codegen

import math.bits

function rot64(x: uint64) -> uint64 {
    let mutable a: uint64 = 0
    a += (x << 7) | (x >> 57)
    a += (x << 8) + (x >> 56)
    a += (x << 9) ^ (x >> 55)
    a += bits::rotate_left64(x, 10)
    return a
}

function rot32(x: uint32) -> uint32 {
    let mutable a: uint32 = 0
    a += (x << 7) | (x >> 25)
    a += (x << 8) + (x >> 24)
    a += (x << 9) ^ (x >> 23)
    a += bits::rotate_left32(x, 10)
    return a
}

function rot16(x: uint16) -> uint16 {
    let mutable a: uint16 = 0
    a += (x << 7) | (x >> 9)
    a += (x << 8) + (x >> 8)
    a += (x << 9) ^ (x >> 7)
    return a
}

function rot8(x: uint8) -> uint8 {
    let mutable a: uint8 = 0
    a += (x << 5) | (x >> 3)
    a += (x << 6) + (x >> 2)
    a += (x << 7) ^ (x >> 1)
    return a
}

function rot64nc(x: uint64, mutable z: uint) -> uint64 {
    let mutable a: uint64 = 0
    z &= 63
    a += (x << z) | (x >> (64 - z))
    a += (x >> z) | (x << (64 - z))
    return a
}

function rot32nc(x: uint32, mutable z: uint) -> uint32 {
    let mutable a: uint32 = 0
    z &= 31
    a += (x << z) | (x >> (32 - z))
    a += (x >> z) | (x << (32 - z))
    return a
}

function rot16nc(x: uint16, mutable z: uint) -> uint16 {
    let mutable a: uint16 = 0
    z &= 15
    a += (x << z) | (x >> (16 - z))
    a += (x >> z) | (x << (16 - z))
    return a
}

function rot8nc(x: uint8, mutable z: uint) -> uint8 {
    let mutable a: uint8 = 0
    z &= 7
    a += (x << z) | (x >> (8 - z))
    a += (x >> z) | (x << (8 - z))
    return a
}

// Issue 18254: rotate after inlining
function f32(x: uint32) -> uint32 {
    return rot32nc(x, 7)
}

function double_rotate(mutable x: uint64) -> uint64 {
    x = (x << 5) | (x >> 59)
    x = (x << 10) | (x >> 54)
    return x
}

function check_masked_rotate32(mutable a: [uint32], r: integer) {
    let mutable i = 0
    a[i] = bits::rotate_left32(a[i], 16) & 0xFF0000
    i += 1
    a[i] = bits::rotate_left32(a[i] & 0xFF, 16)
    i += 1
    a[i] = bits::rotate_left32(a[i], 4) & 0xFF0
    i += 1
    a[i] = bits::rotate_left32(a[i] & 0xFF0000, 16)
    i += 1
    a[i] = bits::rotate_left32(a[i], r) & 0xFF0000
    i += 1
    a[i] = bits::rotate_left32(a[i], r) & 0xFF00
    i += 1
    a[i] = bits::rotate_left32(a[i], r) & 0xFFF00FFF
    i += 1
    a[i] = bits::rotate_left32(a[i], 4) & 0xFFF00FFF
    i += 1
}

// combined arithmetic and rotate on arm64
function check_arithmetic_with_rotate(mutable a: &[uint64; 1000]) {
    a[2] = a[1] & bits::rotate_left64(a[0], 13)
    a[5] = a[4] | bits::rotate_left64(a[3], 13)
    a[8] = a[7] ^ bits::rotate_left64(a[6], 13)
    a[10] = ~bits::rotate_left64(a[9], 13)
    a[13] = a[12] & ~bits::rotate_left64(a[11], 13)
    a[16] = a[15] ^ ~bits::rotate_left64(a[14], 13)
    a[19] = a[18] | ~bits::rotate_left64(a[17], 13)
    if a[18] & bits::rotate_left64(a[19], 13) == 0 {
        a[20] = 1
    }
}
