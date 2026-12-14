// asmcheck -gcflags=-d=converthash=qy
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/math.x
module codegen

import math

let mutable sink64: [float; 8]

function approx(x: float) {
    sink64[0] = math::ceil(x)
    sink64[1] = math::floor(x)
    sink64[2] = math::round(x)
    sink64[3] = math::trunc(x)
    sink64[4] = math::round_to_even(x)
}

function sqrt(x: float) -> float {
    return math::sqrt(x)
}

function sqrt32(x: float32) -> float32 {
    return math::sqrt(x as float) as float32
}

// Check that it's using integer registers
function abs(x: float, y: float) {
    sink64[0] = math::abs(x)
    sink64[1] = -math::abs(y)
}

// Check that it's using integer registers
function abs32(x: float32) -> float32 {
    return math::abs(x as float) as float32
}

// Check that it's using integer registers
function copysign(a: float, b: float, c: float) {
    sink64[0] = math::copysign(a, b)
    sink64[1] = math::copysign(c, -1)
    sink64[2] = math::float64frombits(math::float64bits(a) | (1 << 63))
    sink64[3] = math::copysign(-1, c)
}

function fma(x: float, y: float, z: float) -> float {
    return math::fma(x, y, z)
}

function fms(x: float, y: float, z: float) -> float {
    return math::fma(x, y, -z)
}

function fnms(x: float, y: float, z: float) -> float {
    return math::fma(-x, y, z)
}

function fnma(x: float, y: float, z: float) -> float {
    return math::fma(x, -y, -z)
}

function is_pos_inf(x: float) -> boolean {
    return math::is_inf(x, 1)
}

function is_pos_inf_eq(x: float) -> boolean {
    return x == math::inf(1)
}

function is_pos_inf_cmp(x: float) -> boolean {
    return x > math::MAX_FLOAT64
}

function is_not_pos_inf(x: float) -> boolean {
    return not math::is_inf(x, 1)
}

function is_not_pos_inf_eq(x: float) -> boolean {
    return x != math::inf(1)
}

function is_not_pos_inf_cmp(x: float) -> boolean {
    return x <= math::MAX_FLOAT64
}

function is_neg_inf(x: float) -> boolean {
    return math::is_inf(x, -1)
}

function is_neg_inf_eq(x: float) -> boolean {
    return x == math::inf(-1)
}

function is_neg_inf_cmp(x: float) -> boolean {
    return x < -math::MAX_FLOAT64
}

function is_not_neg_inf(x: float) -> boolean {
    return not math::is_inf(x, -1)
}

function is_not_neg_inf_eq(x: float) -> boolean {
    return x != math::inf(-1)
}

function is_not_neg_inf_cmp(x: float) -> boolean {
    return x >= -math::MAX_FLOAT64
}

function from_float64(f64: float) -> uint64 {
    return math::float64bits(f64 + 1) + 1
}

function from_float32(f32: float32) -> uint32 {
    return math::float32bits(f32 + 1) + 1
}

function to_float64(u64: uint64) -> float {
    return math::float64frombits(u64 + 1) + 1
}

function to_float32(u32: uint32) -> float32 {
    return math::float32frombits(u32 + 1) + 1
}

function constant_check64() -> boolean {
    return 0.5 == 1 as uint32 as float or 1.5 > (1 << 63) as uint64 as float
}

function constant_check32() -> boolean {
    return 0.5 as float32 <= 1 as int64 as float32 and 1.5 as float32 >= (-1 << 31) as int32 as float32
}

function constant_convert32(x: float32) -> float32 {
    if x > math::float32frombits(0x3f800000) {
        return -x
    }
    return x
}

function constant_convert_int32(x: uint32) -> uint32 {
    if x > math::float32bits(1) {
        return -x
    }
    return x
}

function nan_generate64() -> float {
    let zero = 0.0
    let inf = 1 / zero
    let negone = -1.0
    let z0 = zero / zero
    let z1 = zero * inf
    let z2 = math::sqrt(negone)
    return z0 + z1 + z2
}

function nan_generate32() -> float32 {
    let zero = 0.0 as float32
    let inf = 1 / zero
    let z0 = zero / zero
    let z1 = zero * inf
    return z0 + z1
}

function out_of_bounds_conv(mutable i32: &[int32; 2], mutable u32: &[uint32; 2], mutable i64: &[int64; 2], mutable u64: &[uint64; 2]) {
    i32[0] = two40() as int32
    i32[1] = (-two40()) as int32
    u32[0] = two41() as uint32
    u32[1] = minus1() as uint32
    i64[0] = two80() as int64
    i64[1] = (-two80()) as int64
    u64[0] = two81() as uint64
    u64[1] = minus1() as uint64
}

function two40() -> float {
    return 1 << 40
}

function two41() -> float {
    return 1 << 41
}

function two80() -> float {
    return 1 << 80
}

function two81() -> float {
    return 1 << 81
}

function minus1() -> float {
    return -1
}
