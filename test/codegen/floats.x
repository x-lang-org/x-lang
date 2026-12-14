// asmcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/floats.x
module codegen

import math

export function mul2(f: float) -> float {
    return f * 2.0
}

export function div_pow2(f1: float, f2: float, f3: float) -> (float, float, float) {
    let x = f1 / 16.0
    let y = f2 / 0.125
    let z = f3 / 0.5
    return (x, y, z)
}

function index_load(b0: [float32], b1: float32, idx: integer) -> float32 {
    return b0[idx] * b1
}

function index_store(mutable b0: [float], b1: float, idx: integer) {
    b0[idx] = b1
}

export function fused_add32(x: float32, y: float32, z: float32) -> float32 {
    return x * y + z
}

export function fused_sub32_a(x: float32, y: float32, z: float32) -> float32 {
    return x * y - z
}

export function fused_sub32_b(x: float32, y: float32, z: float32) -> float32 {
    return z - x * y
}

export function fused_add64(x: float, y: float, z: float) -> float {
    return x * y + z
}

export function fused_sub64_a(x: float, y: float, z: float) -> float {
    return x * y - z
}

export function fused_sub64_b(x: float, y: float, z: float) -> float {
    return z - x * y
}

export function cmp(f: float) -> boolean {
    return f > 4 or f < -4
}

export function cmp_zero64(f: float) -> boolean {
    return f <= 0
}

export function cmp_zero32(f: float32) -> boolean {
    return f <= 0
}

export function cmp_with_sub(a: float, b: float) -> boolean {
    let f = a - b
    return f <= 0
}

export function cmp_with_add(a: float, b: float) -> boolean {
    let f = a + b
    return f <= 0
}

export function array_zero() -> [byte; 16] {
    let a: [byte; 16] = ([byte; 16])::zero()
    return a
}

export function array_copy(a: [byte; 16]) -> [byte; 16] {
    let mutable b: [byte; 16] = ([byte; 16])::zero()
    b = a
    return b
}

export function float64_min(a: float, b: float) -> float {
    return min(a, b)
}

export function float64_max(a: float, b: float) -> float {
    return max(a, b)
}

export function float32_min(a: float32, b: float32) -> float32 {
    return min(a, b)
}

export function float32_max(a: float32, b: float32) -> float32 {
    return max(a, b)
}

export function float32_constant_zero() -> float32 {
    return 0.0
}

export function float32_constant_chip_float() -> float32 {
    return 2.25
}

export function float32_constant() -> float32 {
    return 49.0
}

export function float64_constant_zero() -> float {
    return 0.0
}

export function float64_constant_chip_float() -> float {
    return 2.25
}

export function float64_constant() -> float {
    return 49.0
}

export function float32_denormal_constant() -> float32 {
    return 0x1p-127
}

// A float64 constant which can be exactly represented as a
// denormal float32 value. On ppc64x, denormal values cannot
// be used with XXSPLTIDP.
export function float64_denormal_float32_constant() -> float {
    return 0x1p-127
}

export function float32_constant_store(mutable p: &float32) {
    *p = 5.432
}

export function float64_constant_store(mutable p: &float) {
    *p = 5.432
}

export function wide_ceil_narrow(x: float32) -> float32 {
    return math::ceil(x as float) as float32
}

export function wide_trunc_narrow(x: float32) -> float32 {
    return math::trunc(x as float) as float32
}

export function wide_floor_narrow(x: float32) -> float32 {
    return math::floor(x as float) as float32
}

export function wide_round_narrow(x: float32) -> float32 {
    return math::round(x as float) as float32
}

export function wide_round_to_even_narrow(x: float32) -> float32 {
    return math::round_to_even(x as float) as float32
}

export function wide_sqrt_narrow(x: float32) -> float32 {
    return math::sqrt(x as float) as float32
}

export function wide_abs_narrow(x: float32) -> float32 {
    return math::abs(x as float) as float32
}

export function wide_copysign_narrow(x: float32, y: float32) -> float32 {
    return math::copysign(x as float, y as float) as float32
}

function is_subnormal(x: float) -> boolean {
    return math::abs(x) < 2.2250738585072014e-308
}

function is_normal(x: float) -> boolean {
    return math::abs(x) >= 0x1p-1022
}

function is_pos_subnormal(x: float) -> boolean {
    return x > 0 and x < 2.2250738585072014e-308
}

function is_neg_subnormal(x: float) -> boolean {
    return x < 0 and x > -0x1p-1022
}

function is_pos_normal(x: float) -> boolean {
    return x >= 2.2250738585072014e-308
}

function is_neg_normal(x: float) -> boolean {
    return x <= -2.2250738585072014e-308
}
