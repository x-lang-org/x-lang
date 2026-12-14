// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test implicit and explicit conversions of constants.

// X 0.0.1 — test/intcvt.x
module main

const CI8 = -1 << 7

const CI16 = (-1 << 15) + 100

const CI32 = (-1 << 31) + 100000

const CI64 = (-1 << 63) + 10000000001

const CU8 = (1 << 8) - 1

const CU16 = (1 << 16) - 1234

const CU32 = (1 << 32) - 1234567

const CU64 = (1 << 64) - 1234567890123

const CF32 = 1e8 + 0.5

const CF64 = -1e8 + 0.5

let i8: int8 = CI8

let i16: int16 = CI16

let i32: int32 = CI32

let i64: int64 = CI64

let u8: uint8 = CU8

let u16: uint16 = CU16

let u32: uint32 = CU32

let u64: uint64 = CU64

function chki8(i: int8, v: int8) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chki16(i: int16, v: int16) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chki32(i: int32, v: int32) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chki64(i: int64, v: int64) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chku8(i: uint8, v: uint8) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chku16(i: uint16, v: uint16) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chku32(i: uint32, v: uint32) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function chku64(i: uint64, v: uint64) {
    if i != v {
        println(i, "!=", v)
        panic("fail")
    }
}

function main() {
    chki8(i8 as int8, (CI8 & 0xff) - (1 << 8))
    chki8(i16 as int8, CI16 & 0xff)
    chki8(i32 as int8, (CI32 & 0xff) - (1 << 8))
    chki8(i64 as int8, CI64 & 0xff)
    chki8(u8 as int8, (CU8 & 0xff) - (1 << 8))
    chki8(u16 as int8, CU16 & 0xff)
    chki8(u32 as int8, CU32 & 0xff)
    chki8(u64 as int8, CU64 & 0xff)
    chki16(i8 as int16, (CI8 & 0xffff) - (1 << 16))
    chki16(i16 as int16, (CI16 & 0xffff) - (1 << 16))
    chki16(i32 as int16, (CI32 & 0xffff) - (1 << 16))
    chki16(i64 as int16, (CI64 & 0xffff) - (1 << 16))
    chki16(u8 as int16, CU8 & 0xffff)
    chki16(u16 as int16, (CU16 & 0xffff) - (1 << 16))
    chki16(u32 as int16, CU32 & 0xffff)
    chki16(u64 as int16, (CU64 & 0xffff) - (1 << 16))
    chki32(i8 as int32, (CI8 & 0xffffffff) - (1 << 32))
    chki32(i16 as int32, (CI16 & 0xffffffff) - (1 << 32))
    chki32(i32 as int32, (CI32 & 0xffffffff) - (1 << 32))
    chki32(i64 as int32, CI64 & 0xffffffff)
    chki32(u8 as int32, CU8 & 0xffffffff)
    chki32(u16 as int32, CU16 & 0xffffffff)
    chki32(u32 as int32, (CU32 & 0xffffffff) - (1 << 32))
    chki32(u64 as int32, (CU64 & 0xffffffff) - (1 << 32))
    chki64(i8 as int64, (CI8 & 0xffffffffffffffff) - (1 << 64))
    chki64(i16 as int64, (CI16 & 0xffffffffffffffff) - (1 << 64))
    chki64(i32 as int64, (CI32 & 0xffffffffffffffff) - (1 << 64))
    chki64(i64 as int64, (CI64 & 0xffffffffffffffff) - (1 << 64))
    chki64(u8 as int64, CU8 & 0xffffffffffffffff)
    chki64(u16 as int64, CU16 & 0xffffffffffffffff)
    chki64(u32 as int64, CU32 & 0xffffffffffffffff)
    chki64(u64 as int64, (CU64 & 0xffffffffffffffff) - (1 << 64))
    chku8(i8 as uint8, CI8 & 0xff)
    chku8(i16 as uint8, CI16 & 0xff)
    chku8(i32 as uint8, CI32 & 0xff)
    chku8(i64 as uint8, CI64 & 0xff)
    chku8(u8 as uint8, CU8 & 0xff)
    chku8(u16 as uint8, CU16 & 0xff)
    chku8(u32 as uint8, CU32 & 0xff)
    chku8(u64 as uint8, CU64 & 0xff)
    chku16(i8 as uint16, CI8 & 0xffff)
    chku16(i16 as uint16, CI16 & 0xffff)
    chku16(i32 as uint16, CI32 & 0xffff)
    chku16(i64 as uint16, CI64 & 0xffff)
    chku16(u8 as uint16, CU8 & 0xffff)
    chku16(u16 as uint16, CU16 & 0xffff)
    chku16(u32 as uint16, CU32 & 0xffff)
    chku16(u64 as uint16, CU64 & 0xffff)
    chku32(i8 as uint32, CI8 & 0xffffffff)
    chku32(i16 as uint32, CI16 & 0xffffffff)
    chku32(i32 as uint32, CI32 & 0xffffffff)
    chku32(i64 as uint32, CI64 & 0xffffffff)
    chku32(u8 as uint32, CU8 & 0xffffffff)
    chku32(u16 as uint32, CU16 & 0xffffffff)
    chku32(u32 as uint32, CU32 & 0xffffffff)
    chku32(u64 as uint32, CU64 & 0xffffffff)
    chku64(i8 as uint64, CI8 & 0xffffffffffffffff)
    chku64(i16 as uint64, CI16 & 0xffffffffffffffff)
    chku64(i32 as uint64, CI32 & 0xffffffffffffffff)
    chku64(i64 as uint64, CI64 & 0xffffffffffffffff)
    chku64(u8 as uint64, CU8 & 0xffffffffffffffff)
    chku64(u16 as uint64, CU16 & 0xffffffffffffffff)
    chku64(u32 as uint64, CU32 & 0xffffffffffffffff)
    chku64(u64 as uint64, CU64 & 0xffffffffffffffff)
}
