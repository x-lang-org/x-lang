// asmcheck
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// These tests check code generation of simd peephole optimizations.
//x:build goexperiment.simd && amd64

// X 0.0.1 — test/codegen/simd.x
module codegen

import math
import simd.archsimd

function vptest1() -> boolean {
    let v1 = archsimd::load_uint64x2([0, 1])
    let v2 = archsimd::load_uint64x2([0, 0])
    return v1.and_not(v2).is_zero()
}

function vptest2() -> boolean {
    let v1 = archsimd::load_uint64x2([0, 1])
    let v2 = archsimd::load_uint64x2([0, 0])
    return v1.and(v2).is_zero()
}

export struct Args2 {
    export v0: archsimd::Uint8x32,
    export v1: archsimd::Uint8x32,
    x: string,
}

//x:noinline
function simd_struct_no_spill(a: Args2) -> archsimd::Uint8x32 {
    return a.v0.xor(a.v1)
}

function simd_struct_wrapper_no_spill(mutable a: Args2) -> archsimd::Uint8x32 {
    a.x = "test"
    return simd_struct_no_spill(a)
}

//x:noinline
function simd_array_no_spill(a: [Args2; 1]) -> archsimd::Uint8x32 {
    return a[0].v0.xor(a[0].v1)
}

function simd_array_wrapper_no_spill(mutable a: [Args2; 1]) -> archsimd::Uint8x32 {
    a[0].x = "test"
    return simd_array_no_spill(a)
}

function simd_feature_guarded_mask_opt() -> archsimd::Int16x16 {
    let x = archsimd::Int16x16 {}
    let y = archsimd::Int16x16 {}
    if archsimd::x86.avx512() {
        let mask = archsimd::mask16x16_from_bits(5)
        return x.add(y).masked(mask)
    }
    let mask = archsimd::mask16x16_from_bits(5)
    return x.add(y).masked(mask)
}

function simd_masked_merge() -> archsimd::Int16x16 {
    let x = archsimd::Int16x16 {}
    let y = archsimd::Int16x16 {}
    if archsimd::x86.avx512() {
        let mask = archsimd::mask16x16_from_bits(5)
        return x.add(y).merge(x, mask)
    }
    let mask = archsimd::mask16x16_from_bits(5)
    return x.add(y).merge(x, mask)
}

let nan = math::nan()

let floats64s = [0, 1, 2, nan, 4, nan, 6, 7, 8, 9, 10, 11, nan, 13, 14, 15]

let sink_int64s = ([int64])::with_length(100)

function simd_is_nan() {
    let x = archsimd::load_float64x4(floats64s)
    let y = archsimd::load_float64x4(floats64s[4..])
    let a = x.is_nan()
    let b = y.is_nan()
    let c = a.or(b)
    c.to_int64x4().store(sink_int64s)
}

function simd_is_na_n512() {
    let x = archsimd::load_float64x8(floats64s)
    let y = archsimd::load_float64x8(floats64s[8..])
    let a = x.is_nan()
    let b = y.is_nan()
    let c = a.or(b)
    c.to_int64x8().store(sink_int64s)
}

function sft_imm_vpsrl() -> archsimd::Uint32x4 {
    let x = archsimd::Uint32x4 {}
    return x.shift_all_right(1)
}

function a_ltb_ltc8_avx512(a: archsimd::Int8x64, b: archsimd::Int8x64, c: archsimd::Int8x64) -> archsimd::Mask8x64 {
    return a.less(b).and(b.less(c))
}

function a_ltb_o_rb_ltc8_avx512(a: archsimd::Int8x64, b: archsimd::Int8x64, c: archsimd::Int8x64) -> archsimd::Mask8x64 {
    return a.less(b).or(b.less(c))
}

function a_ltb_ltc64_avx512(a: archsimd::Int64x8, b: archsimd::Int64x8, c: archsimd::Int64x8) -> archsimd::Mask64x8 {
    return a.less(b).and(b.less(c))
}

function a_ltb_o_rb_ltc64_avx512(a: archsimd::Int64x8, b: archsimd::Int64x8, c: archsimd::Int64x8) -> archsimd::Mask64x8 {
    return a.less(b).or(b.less(c))
}

let global_slice: [uint32] = [1, 2, 3, 4, 5, 6, 7, 8]

function simd_memory_operand_merge() -> archsimd::Uint32x4 {
    let mutable a = archsimd::broadcast_uint32x4(1)
    a = a.add(archsimd::load_uint32x4(global_slice[0..<4]))
    a = a.add(archsimd::load_uint32x4(global_slice[4..<8]))
    return a
}
