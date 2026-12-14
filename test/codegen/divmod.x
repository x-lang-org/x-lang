// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/divmod.x
module codegen

function mul32_uint8(i: uint8) -> uint8 {
    return i * 32
}

function mul32_uint16(i: uint16) -> uint16 {
    return i * 32
}

function mul32_uint32(i: uint32) -> uint32 {
    return i * 32
}

function mul32_uint64(i: uint64) -> uint64 {
    return i * 32
}

function mul_neg32_int8(i: int8) -> int8 {
    return i * -32
}

function mul_neg32_int16(i: int16) -> int16 {
    return i * -32
}

function mul_neg32_int32(i: int32) -> int32 {
    return i * -32
}

function mul_neg32_int64(i: int64) -> int64 {
    return i * -32
}

function div32_int8(i: int8) -> int8 {
    return i / 32
}

function div32_int16(i: int16) -> int16 {
    return i / 32
}

function div32_int32(i: int32) -> int32 {
    return i / 32
}

function div32_int64(i: int64) -> int64 {
    return i / 32
}

function div7_int8(i: int8) -> int8 {
    return i / 7
}

function div7_int16(i: int16) -> int16 {
    return i / 7
}

function div7_int32(i: int32) -> int32 {
    return i / 7
}

function div9_int32(i: int32) -> int32 {
    return i / 9
}

function div7_int64(i: int64) -> int64 {
    return i / 7
}

function div3_int32(i: int32) -> int32 {
    return i / 3
}

function div3_int64(i: int64) -> int64 {
    return i / 3
}

function div7_int16u(i: int16) -> int16 {
    if i < 0 {
        return 0
    }
    return i / 7
}

function div7_int32u(i: int32) -> int32 {
    if i < 0 {
        return 0
    }
    return i / 7
}

function div7_int64u(i: int64) -> int64 {
    if i < 0 {
        return 0
    }
    return i / 7
}

function div7_uint8(i: uint8) -> uint8 {
    return i / 7
}

function div7_uint16(i: uint16) -> uint16 {
    return i / 7
}

function div3_uint16(i: uint16) -> uint16 {
    return i / 3
}

function div3_uint32(i: uint32) -> uint32 {
    return i / 3
}

function div3_uint64(i: uint64) -> uint64 {
    return i / 3
}

function div14_uint16(i: uint16) -> uint16 {
    return i / 14
}

function div14_uint32(i: uint32) -> uint32 {
    return i / 14
}

function div14_uint64(i: uint64) -> uint64 {
    return i / 14
}

function div7_uint16a(i: uint16) -> uint16 {
    return i / 7
}

function div7_uint32(i: uint32) -> uint32 {
    return i / 7
}

function div7_uint64(i: uint64) -> uint64 {
    return i / 7
}

function div12345_uint64(i: uint64) -> uint64 {
    return i / 12345
}

function divis32_uint8(i: uint8) -> boolean {
    return i % 32 == 0
}

function ndivis32_uint8(i: uint8) -> boolean {
    return i % 32 != 0
}

function divis32_uint16(i: uint16) -> boolean {
    return i % 32 == 0
}

function ndivis32_uint16(i: uint16) -> boolean {
    return i % 32 != 0
}

function divis32_uint32(i: uint32) -> boolean {
    return i % 32 == 0
}

function ndivis32_uint32(i: uint32) -> boolean {
    return i % 32 != 0
}

function divis32_uint64(i: uint64) -> boolean {
    return i % 32 == 0
}

function ndivis32_uint64(i: uint64) -> boolean {
    return i % 32 != 0
}

function divis32_int8(i: int8) -> boolean {
    return i % 32 == 0
}

function ndivis32_int8(i: int8) -> boolean {
    return i % 32 != 0
}

function divis32_int16(i: int16) -> boolean {
    return i % 32 == 0
}

function ndivis32_int16(i: int16) -> boolean {
    return i % 32 != 0
}

function divis32_int32(i: int32) -> boolean {
    return i % 32 == 0
}

function ndivis32_int32(i: int32) -> boolean {
    return i % 32 != 0
}

function divis32_int64(i: int64) -> boolean {
    return i % 32 == 0
}

function ndivis32_int64(i: int64) -> boolean {
    return i % 32 != 0
}

function div_divis32_uint8(i: uint8) -> (uint8, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_uint8(i: uint8) -> (uint8, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_uint16(i: uint16) -> (uint16, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_uint16(i: uint16) -> (uint16, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_uint32(i: uint32) -> (uint32, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_uint32(i: uint32) -> (uint32, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_uint64(i: uint64) -> (uint64, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_uint64(i: uint64) -> (uint64, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_int8(i: int8) -> (int8, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_int8(i: int8) -> (int8, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_int16(i: int16) -> (int16, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_int16(i: int16) -> (int16, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_int32(i: int32) -> (int32, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_int32(i: int32) -> (int32, boolean) {
    return (i / 32, i % 32 != 0)
}

function div_divis32_int64(i: int64) -> (int64, boolean) {
    return (i / 32, i % 32 == 0)
}

function div_ndivis32_int64(i: int64) -> (int64, boolean) {
    return (i / 32, i % 32 != 0)
}

function divis6_uint8(i: uint8) -> boolean {
    return i % 6 == 0
}

function ndivis6_uint8(i: uint8) -> boolean {
    return i % 6 != 0
}

function divis6_uint16(i: uint16) -> boolean {
    return i % 6 == 0
}

function ndivis6_uint16(i: uint16) -> boolean {
    return i % 6 != 0
}

function divis6_uint32(i: uint32) -> boolean {
    return i % 6 == 0
}

function ndivis6_uint32(i: uint32) -> boolean {
    return i % 6 != 0
}

function divis6_uint64(i: uint64) -> boolean {
    return i % 6 == 0
}

function ndivis6_uint64(i: uint64) -> boolean {
    return i % 6 != 0
}

function divis6_int8(i: int8) -> boolean {
    return i % 6 == 0
}

function ndivis6_int8(i: int8) -> boolean {
    return i % 6 != 0
}

function divis6_int16(i: int16) -> boolean {
    return i % 6 == 0
}

function ndivis6_int16(i: int16) -> boolean {
    return i % 6 != 0
}

function divis6_int32(i: int32) -> boolean {
    return i % 6 == 0
}

function ndivis6_int32(i: int32) -> boolean {
    return i % 6 != 0
}

function divis6_int64(i: int64) -> boolean {
    return i % 6 == 0
}

function ndivis6_int64(i: int64) -> boolean {
    return i % 6 != 0
}

function div_divis6_uint8(i: uint8) -> (uint8, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_uint8(i: uint8) -> (uint8, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_uint16(i: uint16) -> (uint16, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_uint16(i: uint16) -> (uint16, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_uint32(i: uint32) -> (uint32, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_uint32(i: uint32) -> (uint32, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_uint64(i: uint64) -> (uint64, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_uint64(i: uint64) -> (uint64, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_int8(i: int8) -> (int8, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_int8(i: int8) -> (int8, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_int16(i: int16) -> (int16, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_int16(i: int16) -> (int16, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_int32(i: int32) -> (int32, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_int32(i: int32) -> (int32, boolean) {
    return (i / 6, i % 6 != 0)
}

function div_divis6_int64(i: int64) -> (int64, boolean) {
    return (i / 6, i % 6 == 0)
}

function div_ndivis6_int64(i: int64) -> (int64, boolean) {
    return (i / 6, i % 6 != 0)
}
