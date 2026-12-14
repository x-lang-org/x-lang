// asmcheck
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These tests check ARM64 SIMD code generation and peephole optimizations.
//x:build goexperiment.simd && arm64

// X 0.0.1 — test/codegen/simd_arm64.x
module codegen

import simd.archsimd

//x:noinline
function force_spill() {
}

function spill_around_call(a: archsimd::Int8x16) -> archsimd::Int8x16 {
    force_spill()
    return a
}

let mutable sink_u8: archsimd::Uint8x16

let mutable sink_i8: archsimd::Int8x16

let mutable sink_u16: archsimd::Uint16x8

let mutable sink_u32: archsimd::Uint32x4

let mutable sink_u64: archsimd::Uint64x2

let mutable sink_f32: archsimd::Float32x4

let mutable sink_f64: archsimd::Float64x2

function broadcast_const_imm_fold(k: integer) {
    when k is {
        0 => {
            sink_u8 = archsimd::broadcast_uint8x16(0)
        }
        1 => {
            sink_u8 = archsimd::broadcast_uint8x16(1)
        }
        127 => {
            sink_i8 = archsimd::broadcast_int8x16(127)
        }
        128 => {
            sink_u8 = archsimd::broadcast_uint8x16(128)
        }
        -128 => {
            sink_i8 = archsimd::broadcast_int8x16(-128)
        }
        255 => {
            sink_u8 = archsimd::broadcast_uint8x16(255)
        }
        -1 => {
            sink_i8 = archsimd::broadcast_int8x16(-1)
        }
        -2 => {
            sink_i8 = archsimd::broadcast_int8x16(-2)
        }
        _ => {
            sink_i8 = archsimd::broadcast_int8x16(k as int8)
        }
    }
}

function shift_all_imm_fold(k: integer) {
    when k is {
        100 => {
            sink_i8 = sink_i8.shift_all_left(100)
            sink_u8 = sink_u8.shift_all_right(100)
        }
    }
}

function set_hi_uint32(x: archsimd::Uint32x4, lo: archsimd::Uint32x4) {
    sink_u32 = lo_to_hi_uint32_vec(x, lo)
}

function set_hi_float64(x: archsimd::Float64x2, lo: archsimd::Float64x2) {
    sink_f64 = x.set_elem(1, lo.get_elem(0))
}

function get_hi_float32(x: archsimd::Float32x4) {
    sink_f32 = x.hi_to_lo()
}

function get_hi_float64(x: archsimd::Float64x2) {
    sink_f64 = x.hi_to_lo()
}

function fold_get_hi_set_hi_muls(a: archsimd::Uint16x8, b: archsimd::Uint16x8) -> archsimd::Uint16x8 {
    let w_lo = a.mul_widen_lo(b)
    let w_hi = a.hi_to_lo().mul_widen_lo(b.hi_to_lo())
    let narrow_lo = w_lo.trunc_to_uint16()
    let narrow_hi = w_hi.trunc_to_uint16()
    return lo_to_hi_uint16_vec(narrow_lo, narrow_hi)
}

function carryless_multiplies(x: archsimd::Uint64x2, y: archsimd::Uint64x2) -> archsimd::Uint64x2 {
    let lo = x.carryless_multiply_even(y)
    let hi = x.hi_to_lo().carryless_multiply_even(y.hi_to_lo())
    return lo.xor(hi)
}

function merge_with_not_mask(x: archsimd::Int8x16, y: archsimd::Int8x16, mask: archsimd::Mask8x16, f1: archsimd::Float32x4, f2: archsimd::Float32x4) {
    sink_i8 = x.if_else(mask.not(), y)
    let eq = f1.equal(f2)
    let ne = f1.not_equal(f2)
    let feq = f1.if_else(eq, f2)
    let fne = f1.if_else(ne, f2)
    sink_f32 = fne.add(feq)
}

// lo_to_hi_uint32_vec returns a vector with the lower 64 bits of x preserved and
// the upper 64 bits replaced with the lower 64 bits of lo.
// It routes through Float64x2 to stay in the FP/SIMD register file,
// avoiding a round-trip through a GP register.
function lo_to_hi_uint32_vec(x: archsimd::Uint32x4, lo: archsimd::Uint32x4) -> archsimd::Uint32x4 {
    return x.reshape_to_uint64s().bits_to_float64().set_elem(1, lo.reshape_to_uint64s().bits_to_float64().get_elem(0)).to_bits().reshape_to_uint32s()
}

// lo_to_hi_uint16_vec returns a vector with the lower 64 bits of x preserved and
// the upper 64 bits replaced with the lower 64 bits of lo.
// It routes through Float64x2 to stay in the FP/SIMD register file,
// avoiding a round-trip through a GP register.
function lo_to_hi_uint16_vec(x: archsimd::Uint16x8, lo: archsimd::Uint16x8) -> archsimd::Uint16x8 {
    return x.reshape_to_uint64s().bits_to_float64().set_elem(1, lo.reshape_to_uint64s().bits_to_float64().get_elem(0)).to_bits().reshape_to_uint16s()
}
