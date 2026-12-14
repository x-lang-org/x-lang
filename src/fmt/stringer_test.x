// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/fmt/stringer_test.go
module fmt_test

import fmt as .
import testing

export type TI = integer

export type TI8 = int8

export type TI16 = int16

export type TI32 = int32

export type TI64 = int64

export type TU = uint

export type TU8 = uint8

export type TU16 = uint16

export type TU32 = uint32

export type TU64 = uint64

export type TUI = uintptr

export type TF = float

export type TF32 = float32

export type TF64 = float

export type TB = boolean

export type TS = string

export function (v: TI).string() -> string {
    return sprintf("I: %d", v as integer)
}

export function (v: TI8).string() -> string {
    return sprintf("I8: %d", v as int8)
}

export function (v: TI16).string() -> string {
    return sprintf("I16: %d", v as int16)
}

export function (v: TI32).string() -> string {
    return sprintf("I32: %d", v as int32)
}

export function (v: TI64).string() -> string {
    return sprintf("I64: %d", v as int64)
}

export function (v: TU).string() -> string {
    return sprintf("U: %d", v as uint)
}

export function (v: TU8).string() -> string {
    return sprintf("U8: %d", v as uint8)
}

export function (v: TU16).string() -> string {
    return sprintf("U16: %d", v as uint16)
}

export function (v: TU32).string() -> string {
    return sprintf("U32: %d", v as uint32)
}

export function (v: TU64).string() -> string {
    return sprintf("U64: %d", v as uint64)
}

export function (v: TUI).string() -> string {
    return sprintf("UI: %d", v as uintptr)
}

export function (v: TF).string() -> string {
    return sprintf("F: %f", v as float)
}

export function (v: TF32).string() -> string {
    return sprintf("F32: %f", v as float32)
}

export function (v: TF64).string() -> string {
    return sprintf("F64: %f", v as float)
}

export function (v: TB).string() -> string {
    return sprintf("B: %t", v as boolean)
}

export function (v: TS).string() -> string {
    return sprintf("S: %q", v as string)
}

function check(mutable t: &testing::T, got: string, want: string) {
    if got != want {
        t.common.error(got, "!=", want)
    }
}

export function test_stringer(t: &testing::T) {
    let mutable s = sprintf("%v %v %v %v %v", 0 as TI, 1 as TI8, 2 as TI16, 3 as TI32, 4 as TI64)
    check(t, s, "I: 0 I8: 1 I16: 2 I32: 3 I64: 4")
    s = sprintf("%v %v %v %v %v %v", 5 as TU, 6 as TU8, 7 as TU16, 8 as TU32, 9 as TU64, 10 as TUI)
    check(t, s, "U: 5 U8: 6 U16: 7 U32: 8 U64: 9 UI: 10")
    s = sprintf("%v %v %v", 1.0 as TF, 2.0 as TF32, 3.0 as TF64)
    check(t, s, "F: 1.000000 F32: 2.000000 F64: 3.000000")
    s = sprintf("%v %v", true as TB, "x" as TS)
    check(t, s, "B: true S: \"x\"")
}
