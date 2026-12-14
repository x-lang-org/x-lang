// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify overflow is detected when using numeric constants.
// Does not compile.

// X 0.0.1 — test/const1.x
module main

export interface I {}

// assume all types behave similarly to int8/uint8
export const INT8: int8 = 101

export const MINUS1: int8 = -1

export const UINT8: uint8 = 102

export const CONST = 103

export const FLOAT32: float32 = 104.5

export const FLOAT64: float = 105.5

export const CONST_FLOAT = 106.5

export const BIG: float = 1e300

export const STRING = "abc"

export const BOOL = true

let a1 = INT8 * 100

let a2 = INT8 * -1

let a3 = INT8 * 1000

let a4 = INT8 * (1000 as int8)

let a5 = (INT8 * 1000) as int8

let a6 = (INT8 * (1000 as int8)) as int8

let a7 = INT8 - 2 * INT8 - 2 * INT8

let a8 = INT8 * CONST / 100

let a9 = INT8 * CONST / 100

let b1 = UINT8 * UINT8

let b2 = UINT8 * -1

let b3 = UINT8 - UINT8

let b4 = UINT8 - UINT8 - UINT8

let b5 = (~0) as uint8

let b5a = (~0) as int64

let b6 = ~(0 as uint8)

let b6a = ~(0 as int64)

let b7 = MINUS1 as uint8

let b8 = (-1) as int8 as uint8

let b8a = (-1) as uint8

let b9: byte = (1 << 10) >> 8

let b10: byte = 1 << 10

let b11: byte = ((1 as byte) << 10) >> 8

let b12: byte = 1000

let b13: byte = 1000 as byte

let b14: byte = (100 as byte) * (100 as byte)

let b15: byte = (100 as byte) * 100

let b16: byte = (0 as byte) * 1000

let b16a: byte = 0 * 1000

let b17: byte = (0 as byte) * (1000 as byte)

let b18: byte = UINT8 / 0

let c1: float = BIG

let c2: float = BIG * BIG

let c3: float = (BIG as float) * BIG

let c4 = BIG * BIG

let c5 = BIG / 0

let c6 = 1000 % 1e3

extern function f(_: integer)

function main() {
    f(INT8)
    f(MINUS1)
    f(UINT8)
    f(CONST)
    f(FLOAT32)
    f(FLOAT64)
    f(CONST_FLOAT)
    f(CONST_FLOAT - 0.5)
    f(BIG)
    f(STRING)
    f(BOOL)
}

const PTR = nil
