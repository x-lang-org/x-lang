// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test, near-exhaustive, of converting numbers between types.
// No complex numbers though.

// X 0.0.1 — test/ken/convert.x
module main

let mutable i8: int8

let mutable u8: uint8

let mutable i16: int16

let mutable u16: uint16

let mutable i32: int32

let mutable u32: uint32

let mutable i64: int64

let mutable u64: uint64

let mutable f32: float32

let mutable f64: float

type Big = float

struct T {
    from: integer,
    to: integer,
    val: Big,
}

const TI8 = 1

const TU8 = 2

const TI16 = 3

const TU16 = 4

const TI32 = 5

const TU32 = 6

const TI64 = 7

const TU64 = 8

const TF32 = 9

const TF64 = 10

let x: [T] = [
    T { from: TI8, to: TI8, val: 10 }, T { from: TI8, to: TU8, val: 10 },
    T { from: TI8, to: TI16, val: 10 }, T { from: TI8, to: TU16, val: 10 },
    T { from: TI8, to: TI32, val: 10 }, T { from: TI8, to: TU32, val: 10 },
    T { from: TI8, to: TI64, val: 10 }, T { from: TI8, to: TU64, val: 10 },
    T { from: TI8, to: TF32, val: 10 }, T { from: TI8, to: TF64, val: 10 },
    T { from: TU8, to: TI8, val: 10 }, T { from: TU8, to: TU8, val: 10 },
    T { from: TU8, to: TI16, val: 10 }, T { from: TU8, to: TU16, val: 10 },
    T { from: TU8, to: TI32, val: 10 }, T { from: TU8, to: TU32, val: 10 },
    T { from: TU8, to: TI64, val: 10 }, T { from: TU8, to: TU64, val: 10 },
    T { from: TU8, to: TF32, val: 10 }, T { from: TU8, to: TF64, val: 10 },
    T { from: TI16, to: TI8, val: 10 }, T { from: TI16, to: TU8, val: 10 },
    T { from: TI16, to: TI16, val: 10 }, T { from: TI16, to: TU16, val: 10 },
    T { from: TI16, to: TI32, val: 10 }, T { from: TI16, to: TU32, val: 10 },
    T { from: TI16, to: TI64, val: 10 }, T { from: TI16, to: TU64, val: 10 },
    T { from: TI16, to: TF32, val: 10 }, T { from: TI16, to: TF64, val: 10 },
    T { from: TU16, to: TI8, val: 10 }, T { from: TU16, to: TU8, val: 10 },
    T { from: TU16, to: TI16, val: 10 }, T { from: TU16, to: TU16, val: 10 },
    T { from: TU16, to: TI32, val: 10 }, T { from: TU16, to: TU32, val: 10 },
    T { from: TU16, to: TI64, val: 10 }, T { from: TU16, to: TU64, val: 10 },
    T { from: TU16, to: TF32, val: 10 }, T { from: TU16, to: TF64, val: 10 },
    T { from: TI32, to: TI8, val: 10 }, T { from: TI32, to: TU8, val: 10 },
    T { from: TI32, to: TI16, val: 10 }, T { from: TI32, to: TU16, val: 10 },
    T { from: TI32, to: TI32, val: 10 }, T { from: TI32, to: TU32, val: 10 },
    T { from: TI32, to: TI64, val: 10 }, T { from: TI32, to: TU64, val: 10 },
    T { from: TI32, to: TF32, val: 10 }, T { from: TI32, to: TF64, val: 10 },
    T { from: TU32, to: TI8, val: 10 }, T { from: TU32, to: TU8, val: 10 },
    T { from: TU32, to: TI16, val: 10 }, T { from: TU32, to: TU16, val: 10 },
    T { from: TU32, to: TI32, val: 10 }, T { from: TU32, to: TU32, val: 10 },
    T { from: TU32, to: TI64, val: 10 }, T { from: TU32, to: TU64, val: 10 },
    T { from: TU32, to: TF32, val: 10 }, T { from: TU32, to: TF64, val: 10 },
    T { from: TI64, to: TI8, val: 10 }, T { from: TI64, to: TU8, val: 10 },
    T { from: TI64, to: TI16, val: 10 }, T { from: TI64, to: TU16, val: 10 },
    T { from: TI64, to: TI32, val: 10 }, T { from: TI64, to: TU32, val: 10 },
    T { from: TI64, to: TI64, val: 10 }, T { from: TI64, to: TU64, val: 10 },
    T { from: TI64, to: TF32, val: 10 }, T { from: TI64, to: TF64, val: 10 },
    T { from: TU64, to: TI8, val: 10 }, T { from: TU64, to: TU8, val: 10 },
    T { from: TU64, to: TI16, val: 10 }, T { from: TU64, to: TU16, val: 10 },
    T { from: TU64, to: TI32, val: 10 }, T { from: TU64, to: TU32, val: 10 },
    T { from: TU64, to: TI64, val: 10 }, T { from: TU64, to: TU64, val: 10 },
    T { from: TU64, to: TF32, val: 10 }, T { from: TU64, to: TF64, val: 10 },
    T { from: TF32, to: TI8, val: 10 }, T { from: TF32, to: TU8, val: 10 },
    T { from: TF32, to: TI16, val: 10 }, T { from: TF32, to: TU16, val: 10 },
    T { from: TF32, to: TI32, val: 10 }, T { from: TF32, to: TU32, val: 10 },
    T { from: TF32, to: TI64, val: 10 }, T { from: TF32, to: TU64, val: 10 },
    T { from: TF32, to: TF32, val: 10 }, T { from: TF32, to: TF64, val: 10 },
    T { from: TF64, to: TI8, val: 10 }, T { from: TF64, to: TU8, val: 10 },
    T { from: TF64, to: TI16, val: 10 }, T { from: TF64, to: TU16, val: 10 },
    T { from: TF64, to: TI32, val: 10 }, T { from: TF64, to: TU32, val: 10 },
    T { from: TF64, to: TI64, val: 10 }, T { from: TF64, to: TU64, val: 10 },
    T { from: TF64, to: TF32, val: 10 }, T { from: TF64, to: TF64, val: 10 },
    T { from: TI8, to: TI8, val: -4 }, T { from: TI8, to: TI16, val: -4 },
    T { from: TI8, to: TI32, val: -4 }, T { from: TI8, to: TI64, val: -4 },
    T { from: TI8, to: TF32, val: -4 }, T { from: TI8, to: TF64, val: -4 },
    T { from: TI16, to: TI8, val: -4 }, T { from: TI16, to: TI16, val: -4 },
    T { from: TI16, to: TI32, val: -4 }, T { from: TI16, to: TI64, val: -4 },
    T { from: TI16, to: TF32, val: -4 }, T { from: TI32, to: TI8, val: -4 },
    T { from: TI32, to: TI16, val: -4 }, T { from: TI32, to: TI32, val: -4 },
    T { from: TI32, to: TI64, val: -4 }, T { from: TI32, to: TF32, val: -4 },
    T { from: TI32, to: TF64, val: -4 }, T { from: TI64, to: TI8, val: -4 },
    T { from: TI64, to: TI16, val: -4 }, T { from: TI64, to: TI32, val: -4 },
    T { from: TI64, to: TI64, val: -4 }, T { from: TI64, to: TF32, val: -4 },
    T { from: TF32, to: TI8, val: -4 }, T { from: TF32, to: TI16, val: -4 },
    T { from: TF32, to: TI32, val: -4 }, T { from: TF32, to: TI64, val: -4 },
    T { from: TF32, to: TF32, val: -4 }, T { from: TF64, to: TI8, val: -4 },
    T { from: TF64, to: TI16, val: -4 }, T { from: TF64, to: TI32, val: -4 },
    T { from: TF64, to: TI64, val: -4 }, T { from: TF64, to: TF32, val: -4 },
    T { from: TF64, to: TF64, val: -4 }, T { from: TU8, to: TU8, val: 175 },
    T { from: TU8, to: TI16, val: 175 }, T { from: TU8, to: TU16, val: 175 },
    T { from: TU8, to: TI32, val: 175 }, T { from: TU8, to: TU32, val: 175 },
    T { from: TU8, to: TI64, val: 175 }, T { from: TU8, to: TU64, val: 175 },
    T { from: TU8, to: TF32, val: 175 }, T { from: TU8, to: TF64, val: 175 },
    T { from: TI16, to: TU8, val: 175 }, T { from: TI16, to: TI16, val: 175 },
    T { from: TI16, to: TU16, val: 175 }, T { from: TI16, to: TI32, val: 175 },
    T { from: TI16, to: TU32, val: 175 }, T { from: TI16, to: TI64, val: 175 },
    T { from: TI16, to: TU64, val: 175 }, T { from: TI16, to: TF32, val: 175 },
    T { from: TI16, to: TF64, val: 175 }, T { from: TU16, to: TU8, val: 175 },
    T { from: TU16, to: TI16, val: 175 }, T { from: TU16, to: TU16, val: 175 },
    T { from: TU16, to: TI32, val: 175 }, T { from: TU16, to: TU32, val: 175 },
    T { from: TU16, to: TI64, val: 175 }, T { from: TU16, to: TU64, val: 175 },
    T { from: TU16, to: TF32, val: 175 }, T { from: TU16, to: TF64, val: 175 },
    T { from: TI32, to: TU8, val: 175 }, T { from: TI32, to: TI16, val: 175 },
    T { from: TI32, to: TU16, val: 175 }, T { from: TI32, to: TI32, val: 175 },
    T { from: TI32, to: TU32, val: 175 }, T { from: TI32, to: TI64, val: 175 },
    T { from: TI32, to: TU64, val: 175 }, T { from: TI32, to: TF32, val: 175 },
    T { from: TI32, to: TF64, val: 175 }, T { from: TU32, to: TU8, val: 175 },
    T { from: TU32, to: TI16, val: 175 }, T { from: TU32, to: TU16, val: 175 },
    T { from: TU32, to: TI32, val: 175 }, T { from: TU32, to: TU32, val: 175 },
    T { from: TU32, to: TI64, val: 175 }, T { from: TU32, to: TU64, val: 175 },
    T { from: TU32, to: TF32, val: 175 }, T { from: TU32, to: TF64, val: 175 },
    T { from: TI64, to: TU8, val: 175 }, T { from: TI64, to: TI16, val: 175 },
    T { from: TI64, to: TU16, val: 175 }, T { from: TI64, to: TI32, val: 175 },
    T { from: TI64, to: TU32, val: 175 }, T { from: TI64, to: TI64, val: 175 },
    T { from: TI64, to: TU64, val: 175 }, T { from: TI64, to: TF32, val: 175 },
    T { from: TI64, to: TF64, val: 175 }, T { from: TU64, to: TU8, val: 175 },
    T { from: TU64, to: TI16, val: 175 }, T { from: TU64, to: TU16, val: 175 },
    T { from: TU64, to: TI32, val: 175 }, T { from: TU64, to: TU32, val: 175 },
    T { from: TU64, to: TI64, val: 175 }, T { from: TU64, to: TU64, val: 175 },
    T { from: TU64, to: TF32, val: 175 }, T { from: TU64, to: TF64, val: 175 },
    T { from: TF32, to: TU8, val: 175 }, T { from: TF32, to: TI16, val: 175 },
    T { from: TF32, to: TU16, val: 175 }, T { from: TF32, to: TI32, val: 175 },
    T { from: TF32, to: TU32, val: 175 }, T { from: TF32, to: TI64, val: 175 },
    T { from: TF32, to: TU64, val: 175 }, T { from: TF32, to: TF32, val: 175 },
    T { from: TF32, to: TF64, val: 175 }, T { from: TF64, to: TU8, val: 175 },
    T { from: TF64, to: TI16, val: 175 }, T { from: TF64, to: TU16, val: 175 },
    T { from: TF64, to: TI32, val: 175 }, T { from: TF64, to: TU32, val: 175 },
    T { from: TF64, to: TI64, val: 175 }, T { from: TF64, to: TU64, val: 175 },
    T { from: TF64, to: TF32, val: 175 }, T { from: TF64, to: TF64, val: 175 },
    T { from: TU16, to: TU16, val: 41259 }, T { from: TU16, to: TI32, val: 41259 },
    T { from: TU16, to: TI64, val: 41259 }, T { from: TU16, to: TU64, val: 41259 },
    T { from: TU16, to: TF32, val: 41259 }, T { from: TU16, to: TF64, val: 41259 },
    T { from: TI32, to: TU16, val: 41259 }, T { from: TI32, to: TI32, val: 41259 },
    T { from: TI32, to: TU32, val: 41259 }, T { from: TI32, to: TI64, val: 41259 },
    T { from: TI32, to: TU64, val: 41259 }, T { from: TI32, to: TF32, val: 41259 },
    T { from: TI32, to: TF64, val: 41259 }, T { from: TU32, to: TU16, val: 41259 },
    T { from: TU32, to: TI32, val: 41259 }, T { from: TU32, to: TU32, val: 41259 },
    T { from: TU32, to: TI64, val: 41259 }, T { from: TU32, to: TU64, val: 41259 },
    T { from: TU32, to: TF32, val: 41259 }, T { from: TU32, to: TF64, val: 41259 },
    T { from: TI64, to: TU16, val: 41259 }, T { from: TI64, to: TI32, val: 41259 },
    T { from: TI64, to: TU32, val: 41259 }, T { from: TI64, to: TI64, val: 41259 },
    T { from: TI64, to: TU64, val: 41259 }, T { from: TI64, to: TF32, val: 41259 },
    T { from: TI64, to: TF64, val: 41259 }, T { from: TU64, to: TU16, val: 41259 },
    T { from: TU64, to: TI32, val: 41259 }, T { from: TU64, to: TU32, val: 41259 },
    T { from: TU64, to: TI64, val: 41259 }, T { from: TU64, to: TU64, val: 41259 },
    T { from: TU64, to: TF32, val: 41259 }, T { from: TU64, to: TF64, val: 41259 },
    T { from: TF32, to: TU16, val: 41259 }, T { from: TF32, to: TI32, val: 41259 },
    T { from: TF32, to: TU32, val: 41259 }, T { from: TF32, to: TI64, val: 41259 },
    T { from: TF32, to: TU64, val: 41259 }, T { from: TF32, to: TF32, val: 41259 },
    T { from: TF32, to: TF64, val: 41259 }, T { from: TF64, to: TU16, val: 41259 },
    T { from: TF64, to: TI32, val: 41259 }, T { from: TF64, to: TU32, val: 41259 },
    T { from: TF64, to: TI64, val: 41259 }, T { from: TF64, to: TU64, val: 41259 },
    T { from: TF64, to: TF32, val: 41259 }, T { from: TF64, to: TF64, val: 41259 },
    T { from: TU32, to: TU32, val: 3758096384 }, T { from: TU32, to: TI64, val: 3758096384 },
    T { from: TU32, to: TU64, val: 3758096384 }, T { from: TU32, to: TF32, val: 3758096384 },
    T { from: TU32, to: TF64, val: 3758096384 }, T { from: TI64, to: TU32, val: 3758096384 },
    T { from: TI64, to: TI64, val: 3758096384 }, T { from: TI64, to: TU64, val: 3758096384 },
    T { from: TI64, to: TF32, val: 3758096384 }, T { from: TI64, to: TF64, val: 3758096384 },
    T { from: TU64, to: TU32, val: 3758096384 }, T { from: TU64, to: TI64, val: 3758096384 },
    T { from: TU64, to: TU64, val: 3758096384 }, T { from: TU64, to: TF32, val: 3758096384 },
    T { from: TU64, to: TF64, val: 3758096384 }, T { from: TF32, to: TU32, val: 3758096384 },
    T { from: TF32, to: TI64, val: 3758096384 }, T { from: TF32, to: TU64, val: 3758096384 },
    T { from: TF32, to: TF32, val: 3758096384 }, T { from: TF32, to: TF64, val: 3758096384 },
    T { from: TF64, to: TU32, val: 3758096384 }, T { from: TF64, to: TI64, val: 3758096384 },
    T { from: TF64, to: TU64, val: 3758096384 }, T { from: TF64, to: TF32, val: 3758096384 },
    T { from: TF64, to: TF64, val: 3758096384 },
    T { from: TU64, to: TU64, val: 16717361816799281152 },
    T { from: TU64, to: TF32, val: 16717361816799281152 },
    T { from: TU64, to: TF64, val: 16717361816799281152 },
    T { from: TF32, to: TU64, val: 16717361816799281152 },
    T { from: TF32, to: TF32, val: 16717361816799281152 },
    T { from: TF32, to: TF64, val: 16717361816799281152 },
    T { from: TF64, to: TU64, val: 16717361816799281152 },
    T { from: TF64, to: TF32, val: 16717361816799281152 },
    T { from: TF64, to: TF64, val: 16717361816799281152 }
]

function main() {
    {
        let mutable i = 0
        while i < x.length() {
            let v = x[i].val
            let mutable w = 0 as Big
            let f = x[i].from
            let t = x[i].to
            i8 = 0
            u8 = 0
            i16 = 0
            u16 = 0
            i32 = 0
            u32 = 0
            i64 = 0
            u64 = 0
            f32 = 0
            f64 = 0
            when f * 100 + t is {
                TI8 * 100 + TI8 => {
                    i8 = v as int8
                    i8 = i8 as int8
                    w = i8 as Big
                }
                TI8 * 100 + TU8 => {
                    i8 = v as int8
                    u8 = i8 as uint8
                    w = u8 as Big
                }
                TI8 * 100 + TI16 => {
                    i8 = v as int8
                    i16 = i8 as int16
                    w = i16 as Big
                }
                TI8 * 100 + TU16 => {
                    i8 = v as int8
                    u16 = i8 as uint16
                    w = u16 as Big
                }
                TI8 * 100 + TI32 => {
                    i8 = v as int8
                    i32 = i8 as int32
                    w = i32 as Big
                }
                TI8 * 100 + TU32 => {
                    i8 = v as int8
                    u32 = i8 as uint32
                    w = u32 as Big
                }
                TI8 * 100 + TI64 => {
                    i8 = v as int8
                    i64 = i8 as int64
                    w = i64 as Big
                }
                TI8 * 100 + TU64 => {
                    i8 = v as int8
                    u64 = i8 as uint64
                    w = u64 as Big
                }
                TI8 * 100 + TF32 => {
                    i8 = v as int8
                    f32 = i8 as float32
                    w = f32 as Big
                }
                TI8 * 100 + TF64 => {
                    i8 = v as int8
                    f64 = i8 as float
                    w = f64 as Big
                }
                TU8 * 100 + TI8 => {
                    u8 = v as uint8
                    i8 = u8 as int8
                    w = i8 as Big
                }
                TU8 * 100 + TU8 => {
                    u8 = v as uint8
                    u8 = u8 as uint8
                    w = u8 as Big
                }
                TU8 * 100 + TI16 => {
                    u8 = v as uint8
                    i16 = u8 as int16
                    w = i16 as Big
                }
                TU8 * 100 + TU16 => {
                    u8 = v as uint8
                    u16 = u8 as uint16
                    w = u16 as Big
                }
                TU8 * 100 + TI32 => {
                    u8 = v as uint8
                    i32 = u8 as int32
                    w = i32 as Big
                }
                TU8 * 100 + TU32 => {
                    u8 = v as uint8
                    u32 = u8 as uint32
                    w = u32 as Big
                }
                TU8 * 100 + TI64 => {
                    u8 = v as uint8
                    i64 = u8 as int64
                    w = i64 as Big
                }
                TU8 * 100 + TU64 => {
                    u8 = v as uint8
                    u64 = u8 as uint64
                    w = u64 as Big
                }
                TU8 * 100 + TF32 => {
                    u8 = v as uint8
                    f32 = u8 as float32
                    w = f32 as Big
                }
                TU8 * 100 + TF64 => {
                    u8 = v as uint8
                    f64 = u8 as float
                    w = f64 as Big
                }
                TI16 * 100 + TI8 => {
                    i16 = v as int16
                    i8 = i16 as int8
                    w = i8 as Big
                }
                TI16 * 100 + TU8 => {
                    i16 = v as int16
                    u8 = i16 as uint8
                    w = u8 as Big
                }
                TI16 * 100 + TI16 => {
                    i16 = v as int16
                    i16 = i16 as int16
                    w = i16 as Big
                }
                TI16 * 100 + TU16 => {
                    i16 = v as int16
                    u16 = i16 as uint16
                    w = u16 as Big
                }
                TI16 * 100 + TI32 => {
                    i16 = v as int16
                    i32 = i16 as int32
                    w = i32 as Big
                }
                TI16 * 100 + TU32 => {
                    i16 = v as int16
                    u32 = i16 as uint32
                    w = u32 as Big
                }
                TI16 * 100 + TI64 => {
                    i16 = v as int16
                    i64 = i16 as int64
                    w = i64 as Big
                }
                TI16 * 100 + TU64 => {
                    i16 = v as int16
                    u64 = i16 as uint64
                    w = u64 as Big
                }
                TI16 * 100 + TF32 => {
                    i16 = v as int16
                    f32 = i16 as float32
                    w = f32 as Big
                }
                TI16 * 100 + TF64 => {
                    i16 = v as int16
                    f64 = i16 as float
                    w = f64 as Big
                }
                TU16 * 100 + TI8 => {
                    u16 = v as uint16
                    i8 = u16 as int8
                    w = i8 as Big
                }
                TU16 * 100 + TU8 => {
                    u16 = v as uint16
                    u8 = u16 as uint8
                    w = u8 as Big
                }
                TU16 * 100 + TI16 => {
                    u16 = v as uint16
                    i16 = u16 as int16
                    w = i16 as Big
                }
                TU16 * 100 + TU16 => {
                    u16 = v as uint16
                    u16 = u16 as uint16
                    w = u16 as Big
                }
                TU16 * 100 + TI32 => {
                    u16 = v as uint16
                    i32 = u16 as int32
                    w = i32 as Big
                }
                TU16 * 100 + TU32 => {
                    u16 = v as uint16
                    u32 = u16 as uint32
                    w = u32 as Big
                }
                TU16 * 100 + TI64 => {
                    u16 = v as uint16
                    i64 = u16 as int64
                    w = i64 as Big
                }
                TU16 * 100 + TU64 => {
                    u16 = v as uint16
                    u64 = u16 as uint64
                    w = u64 as Big
                }
                TU16 * 100 + TF32 => {
                    u16 = v as uint16
                    f32 = u16 as float32
                    w = f32 as Big
                }
                TU16 * 100 + TF64 => {
                    u16 = v as uint16
                    f64 = u16 as float
                    w = f64 as Big
                }
                TI32 * 100 + TI8 => {
                    i32 = v as int32
                    i8 = i32 as int8
                    w = i8 as Big
                }
                TI32 * 100 + TU8 => {
                    i32 = v as int32
                    u8 = i32 as uint8
                    w = u8 as Big
                }
                TI32 * 100 + TI16 => {
                    i32 = v as int32
                    i16 = i32 as int16
                    w = i16 as Big
                }
                TI32 * 100 + TU16 => {
                    i32 = v as int32
                    u16 = i32 as uint16
                    w = u16 as Big
                }
                TI32 * 100 + TI32 => {
                    i32 = v as int32
                    i32 = i32 as int32
                    w = i32 as Big
                }
                TI32 * 100 + TU32 => {
                    i32 = v as int32
                    u32 = i32 as uint32
                    w = u32 as Big
                }
                TI32 * 100 + TI64 => {
                    i32 = v as int32
                    i64 = i32 as int64
                    w = i64 as Big
                }
                TI32 * 100 + TU64 => {
                    i32 = v as int32
                    u64 = i32 as uint64
                    w = u64 as Big
                }
                TI32 * 100 + TF32 => {
                    i32 = v as int32
                    f32 = i32 as float32
                    w = f32 as Big
                }
                TI32 * 100 + TF64 => {
                    i32 = v as int32
                    f64 = i32 as float
                    w = f64 as Big
                }
                TU32 * 100 + TI8 => {
                    u32 = v as uint32
                    i8 = u32 as int8
                    w = i8 as Big
                }
                TU32 * 100 + TU8 => {
                    u32 = v as uint32
                    u8 = u32 as uint8
                    w = u8 as Big
                }
                TU32 * 100 + TI16 => {
                    u32 = v as uint32
                    i16 = u32 as int16
                    w = i16 as Big
                }
                TU32 * 100 + TU16 => {
                    u32 = v as uint32
                    u16 = u32 as uint16
                    w = u16 as Big
                }
                TU32 * 100 + TI32 => {
                    u32 = v as uint32
                    i32 = u32 as int32
                    w = i32 as Big
                }
                TU32 * 100 + TU32 => {
                    u32 = v as uint32
                    u32 = u32 as uint32
                    w = u32 as Big
                }
                TU32 * 100 + TI64 => {
                    u32 = v as uint32
                    i64 = u32 as int64
                    w = i64 as Big
                }
                TU32 * 100 + TU64 => {
                    u32 = v as uint32
                    u64 = u32 as uint64
                    w = u64 as Big
                }
                TU32 * 100 + TF32 => {
                    u32 = v as uint32
                    f32 = u32 as float32
                    w = f32 as Big
                }
                TU32 * 100 + TF64 => {
                    u32 = v as uint32
                    f64 = u32 as float
                    w = f64 as Big
                }
                TI64 * 100 + TI8 => {
                    i64 = v as int64
                    i8 = i64 as int8
                    w = i8 as Big
                }
                TI64 * 100 + TU8 => {
                    i64 = v as int64
                    u8 = i64 as uint8
                    w = u8 as Big
                }
                TI64 * 100 + TI16 => {
                    i64 = v as int64
                    i16 = i64 as int16
                    w = i16 as Big
                }
                TI64 * 100 + TU16 => {
                    i64 = v as int64
                    u16 = i64 as uint16
                    w = u16 as Big
                }
                TI64 * 100 + TI32 => {
                    i64 = v as int64
                    i32 = i64 as int32
                    w = i32 as Big
                }
                TI64 * 100 + TU32 => {
                    i64 = v as int64
                    u32 = i64 as uint32
                    w = u32 as Big
                }
                TI64 * 100 + TI64 => {
                    i64 = v as int64
                    i64 = i64 as int64
                    w = i64 as Big
                }
                TI64 * 100 + TU64 => {
                    i64 = v as int64
                    u64 = i64 as uint64
                    w = u64 as Big
                }
                TI64 * 100 + TF32 => {
                    i64 = v as int64
                    f32 = i64 as float32
                    w = f32 as Big
                }
                TI64 * 100 + TF64 => {
                    i64 = v as int64
                    f64 = i64 as float
                    w = f64 as Big
                }
                TU64 * 100 + TI8 => {
                    u64 = v as uint64
                    i8 = u64 as int8
                    w = i8 as Big
                }
                TU64 * 100 + TU8 => {
                    u64 = v as uint64
                    u8 = u64 as uint8
                    w = u8 as Big
                }
                TU64 * 100 + TI16 => {
                    u64 = v as uint64
                    i16 = u64 as int16
                    w = i16 as Big
                }
                TU64 * 100 + TU16 => {
                    u64 = v as uint64
                    u16 = u64 as uint16
                    w = u16 as Big
                }
                TU64 * 100 + TI32 => {
                    u64 = v as uint64
                    i32 = u64 as int32
                    w = i32 as Big
                }
                TU64 * 100 + TU32 => {
                    u64 = v as uint64
                    u32 = u64 as uint32
                    w = u32 as Big
                }
                TU64 * 100 + TI64 => {
                    u64 = v as uint64
                    i64 = u64 as int64
                    w = i64 as Big
                }
                TU64 * 100 + TU64 => {
                    u64 = v as uint64
                    u64 = u64 as uint64
                    w = u64 as Big
                }
                TU64 * 100 + TF32 => {
                    u64 = v as uint64
                    f32 = u64 as float32
                    w = f32 as Big
                }
                TU64 * 100 + TF64 => {
                    u64 = v as uint64
                    f64 = u64 as float
                    w = f64 as Big
                }
                TF32 * 100 + TI8 => {
                    f32 = v as float32
                    i8 = f32 as int8
                    w = i8 as Big
                }
                TF32 * 100 + TU8 => {
                    f32 = v as float32
                    u8 = f32 as uint8
                    w = u8 as Big
                }
                TF32 * 100 + TI16 => {
                    f32 = v as float32
                    i16 = f32 as int16
                    w = i16 as Big
                }
                TF32 * 100 + TU16 => {
                    f32 = v as float32
                    u16 = f32 as uint16
                    w = u16 as Big
                }
                TF32 * 100 + TI32 => {
                    f32 = v as float32
                    i32 = f32 as int32
                    w = i32 as Big
                }
                TF32 * 100 + TU32 => {
                    f32 = v as float32
                    u32 = f32 as uint32
                    w = u32 as Big
                }
                TF32 * 100 + TI64 => {
                    f32 = v as float32
                    i64 = f32 as int64
                    w = i64 as Big
                }
                TF32 * 100 + TU64 => {
                    f32 = v as float32
                    u64 = f32 as uint64
                    w = u64 as Big
                }
                TF32 * 100 + TF32 => {
                    f32 = v as float32
                    f32 = f32 as float32
                    w = f32 as Big
                }
                TF32 * 100 + TF64 => {
                    f32 = v as float32
                    f64 = f32 as float
                    w = f64 as Big
                }
                TF64 * 100 + TI8 => {
                    f64 = v as float
                    i8 = f64 as int8
                    w = i8 as Big
                }
                TF64 * 100 + TU8 => {
                    f64 = v as float
                    u8 = f64 as uint8
                    w = u8 as Big
                }
                TF64 * 100 + TI16 => {
                    f64 = v as float
                    i16 = f64 as int16
                    w = i16 as Big
                }
                TF64 * 100 + TU16 => {
                    f64 = v as float
                    u16 = f64 as uint16
                    w = u16 as Big
                }
                TF64 * 100 + TI32 => {
                    f64 = v as float
                    i32 = f64 as int32
                    w = i32 as Big
                }
                TF64 * 100 + TU32 => {
                    f64 = v as float
                    u32 = f64 as uint32
                    w = u32 as Big
                }
                TF64 * 100 + TI64 => {
                    f64 = v as float
                    i64 = f64 as int64
                    w = i64 as Big
                }
                TF64 * 100 + TU64 => {
                    f64 = v as float
                    u64 = f64 as uint64
                    w = u64 as Big
                }
                TF64 * 100 + TF32 => {
                    f64 = v as float
                    f32 = f64 as float32
                    w = f32 as Big
                }
                TF64 * 100 + TF64 => {
                    f64 = v as float
                    f64 = f64 as float
                    w = f64 as Big
                }
                _ => {
                    println("missing case", i, v, f, t)
                    w = v
                }
            }
            if v != w {
                println(i, v, w, f, t)
            }
            i += 1
        }
    }
}
