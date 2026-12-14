// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/unary_amd64_test.go
module simd_test

import math
import simd.archsimd
import testing

export function test_abs_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::abs, map1<float32>(abs))
    test_float64x4_unary(t, archsimd::Float64x4::abs, map1<float>(abs))
    if archsimd::x86.avx2() {
        test_int8x32_unary(t, archsimd::Int8x32::abs, map1<int8>(abs))
        test_int16x16_unary(t, archsimd::Int16x16::abs, map1<int16>(abs))
        test_int32x8_unary(t, archsimd::Int32x8::abs, map1<int32>(abs))
    }
    if archsimd::x86.avx512() {
        test_int8x64_unary(t, archsimd::Int8x64::abs, map1<int8>(abs))
        test_int16x32_unary(t, archsimd::Int16x32::abs, map1<int16>(abs))
        test_int32x16_unary(t, archsimd::Int32x16::abs, map1<int32>(abs))
        test_int64x4_unary(t, archsimd::Int64x4::abs, map1<int64>(abs))
        test_int64x8_unary(t, archsimd::Int64x8::abs, map1<int64>(abs))
        test_float32x16_unary(t, archsimd::Float32x16::abs, map1<float32>(abs))
        test_float64x8_unary(t, archsimd::Float64x8::abs, map1<float>(abs))
    }
}

export function test_neg_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::neg, map1<float32>(neg))
    test_float64x4_unary(t, archsimd::Float64x4::neg, map1<float>(neg))
    if archsimd::x86.avx2() {
        test_int8x32_unary(t, archsimd::Int8x32::neg, map1<int8>(neg))
        test_int16x16_unary(t, archsimd::Int16x16::neg, map1<int16>(neg))
        test_int32x8_unary(t, archsimd::Int32x8::neg, map1<int32>(neg))
        test_int64x4_unary(t, archsimd::Int64x4::neg, map1<int64>(neg))
    }
    if archsimd::x86.avx512() {
        test_float32x16_unary(t, archsimd::Float32x16::neg, map1<float32>(neg))
        test_float64x8_unary(t, archsimd::Float64x8::neg, map1<float>(neg))
        test_int8x64_unary(t, archsimd::Int8x64::neg, map1<int8>(neg))
        test_int16x32_unary(t, archsimd::Int16x32::neg, map1<int16>(neg))
        test_int32x16_unary(t, archsimd::Int32x16::neg, map1<int32>(neg))
        test_int64x8_unary(t, archsimd::Int64x8::neg, map1<int64>(neg))
    }
}

export function test_ceil_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::ceil, ceil_slice<float32>)
    test_float64x4_unary(t, archsimd::Float64x4::ceil, ceil_slice<float>)
    if archsimd::x86.avx512() {
    }
}

export function test_floor_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::floor, floor_slice<float32>)
    test_float64x4_unary(t, archsimd::Float64x4::floor, floor_slice<float>)
    if archsimd::x86.avx512() {
    }
}

export function test_trunc_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::trunc, trunc_slice<float32>)
    test_float64x4_unary(t, archsimd::Float64x4::trunc, trunc_slice<float>)
    if archsimd::x86.avx512() {
    }
}

export function test_round_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::round, round_slice<float32>)
    test_float64x4_unary(t, archsimd::Float64x4::round, round_slice<float>)
    if archsimd::x86.avx512() {
    }
}

export function test_sqrt_amd64(t: &testing::T) {
    test_float32x8_unary(t, archsimd::Float32x8::sqrt, sqrt_slice<float32>)
    test_float64x4_unary(t, archsimd::Float64x4::sqrt, sqrt_slice<float>)
    if archsimd::x86.avx512() {
        test_float32x16_unary(t, archsimd::Float32x16::sqrt, sqrt_slice<float32>)
        test_float64x8_unary(t, archsimd::Float64x8::sqrt, sqrt_slice<float>)
    }
}

export function test_not_amd64(t: &testing::T) {
    test_int16x8_unary(t, archsimd::Int16x8::not, map1<int16>(negate))
    if archsimd::x86.avx2() {
        test_int8x32_unary(t, archsimd::Int8x32::not, map1<int8>(negate))
        test_int16x16_unary(t, archsimd::Int16x16::not, map1<int16>(negate))
        test_int32x8_unary(t, archsimd::Int32x8::not, map1<int32>(negate))
    }
}

export function test_ceil_scaled_residue(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.skip("Needs AVX512")
    }
    test_float64x8_unary_flaky(t, function(x: archsimd::Float64x8) -> archsimd::Float64x8 {
        return x.ceil_scaled_residue(0)
    }, map1(ceil_residue_for_precision<float>(0)), 0.001)
    test_float64x8_unary_flaky(t, function(x: archsimd::Float64x8) -> archsimd::Float64x8 {
        return x.ceil_scaled_residue(1)
    }, map1(ceil_residue_for_precision<float>(1)), 0.001)
    test_float64x8_unary(t, function(x: archsimd::Float64x8) -> archsimd::Float64x8 {
        return x.sub(x.ceil_scaled(0))
    }, map1<float>(function(x: float) -> float {
        return x - math::ceil(x)
    }))
}

export function test_convert(t: &testing::T) {
    test_float64x2_convert_to_float32(t, archsimd::Float64x2::convert_to_float32, map1n<float>(to_float32, 4))
    test_float64x4_convert_to_float32(t, archsimd::Float64x4::convert_to_float32, map1<float>(to_float32))
    test_float32x4_convert_to_float64(t, archsimd::Float32x4::convert_to_float64, map1<float32>(to_float64))
    test_float32x4_convert_to_int32(t, archsimd::Float32x4::convert_to_int32, map1<float32>(float_to_int32_x86))
    test_float32x8_convert_to_int32(t, archsimd::Float32x8::convert_to_int32, map1<float32>(float_to_int32_x86))
    test_float64x2_convert_to_int32(t, archsimd::Float64x2::convert_to_int32, map1n<float>(float_to_int32_x86, 4))
    test_float64x4_convert_to_int32(t, archsimd::Float64x4::convert_to_int32, map1<float>(float_to_int32_x86))
    test_int32x4_convert_to_float32(t, archsimd::Int32x4::convert_to_float32, map1<int32>(to_float32))
    test_int32x8_convert_to_float32(t, archsimd::Int32x8::convert_to_float32, map1<int32>(to_float32))
    test_int32x4_convert_to_float64(t, archsimd::Int32x4::convert_to_float64, map1<int32>(to_float64))
    if archsimd::x86.avx512() {
        test_float32x8_convert_to_float64(t, archsimd::Float32x8::convert_to_float64, map1<float32>(to_float64))
        test_float64x8_convert_to_float32(t, archsimd::Float64x8::convert_to_float32, map1<float>(to_float32))
        test_float32x16_convert_to_int32(t, archsimd::Float32x16::convert_to_int32, map1<float32>(float_to_int32_x86))
        test_float64x8_convert_to_int32(t, archsimd::Float64x8::convert_to_int32, map1<float>(float_to_int32_x86))
        test_float32x4_convert_to_int64(t, archsimd::Float32x4::convert_to_int64, map1<float32>(float_to_int64_x86))
        test_float32x8_convert_to_int64(t, archsimd::Float32x8::convert_to_int64, map1<float32>(float_to_int64_x86))
        test_float64x2_convert_to_int64(t, archsimd::Float64x2::convert_to_int64, map1<float>(float_to_int64_x86))
        test_float64x4_convert_to_int64(t, archsimd::Float64x4::convert_to_int64, map1<float>(float_to_int64_x86))
        test_float64x8_convert_to_int64(t, archsimd::Float64x8::convert_to_int64, map1<float>(float_to_int64_x86))
        test_float32x4_convert_to_uint32(t, archsimd::Float32x4::convert_to_uint32, map1<float32>(float_to_uint32_x86))
        test_float32x8_convert_to_uint32(t, archsimd::Float32x8::convert_to_uint32, map1<float32>(float_to_uint32_x86))
        test_float32x16_convert_to_uint32(t, archsimd::Float32x16::convert_to_uint32, map1<float32>(float_to_uint32_x86))
        test_float64x2_convert_to_uint32(t, archsimd::Float64x2::convert_to_uint32, map1n<float>(float_to_uint32_x86, 4))
        test_float64x4_convert_to_uint32(t, archsimd::Float64x4::convert_to_uint32, map1<float>(float_to_uint32_x86))
        test_float64x8_convert_to_uint32(t, archsimd::Float64x8::convert_to_uint32, map1<float>(float_to_uint32_x86))
        test_float32x4_convert_to_uint64(t, archsimd::Float32x4::convert_to_uint64, map1<float32>(float_to_uint64_x86))
        test_float32x8_convert_to_uint64(t, archsimd::Float32x8::convert_to_uint64, map1<float32>(float_to_uint64_x86))
        test_float64x2_convert_to_uint64(t, archsimd::Float64x2::convert_to_uint64, map1<float>(float_to_uint64_x86))
        test_float64x4_convert_to_uint64(t, archsimd::Float64x4::convert_to_uint64, map1<float>(float_to_uint64_x86))
        test_float64x8_convert_to_uint64(t, archsimd::Float64x8::convert_to_uint64, map1<float>(float_to_uint64_x86))
        test_int32x16_convert_to_float32(t, archsimd::Int32x16::convert_to_float32, map1<int32>(to_float32))
        test_int64x2_convert_to_float32(t, archsimd::Int64x2::convert_to_float32, map1n<int64>(to_float32, 4))
        test_int64x4_convert_to_float32(t, archsimd::Int64x4::convert_to_float32, map1<int64>(to_float32))
        test_int64x8_convert_to_float32(t, archsimd::Int64x8::convert_to_float32, map1<int64>(to_float32))
        test_int64x2_convert_to_float64(t, archsimd::Int64x2::convert_to_float64, map1<int64>(to_float64))
        test_int64x4_convert_to_float64(t, archsimd::Int64x4::convert_to_float64, map1<int64>(to_float64))
        test_int64x8_convert_to_float64(t, archsimd::Int64x8::convert_to_float64, map1<int64>(to_float64))
        test_uint32x4_convert_to_float32(t, archsimd::Uint32x4::convert_to_float32, map1<uint32>(to_float32))
        test_uint32x8_convert_to_float32(t, archsimd::Uint32x8::convert_to_float32, map1<uint32>(to_float32))
        test_uint32x16_convert_to_float32(t, archsimd::Uint32x16::convert_to_float32, map1<uint32>(to_float32))
        test_uint64x2_convert_to_float32(t, archsimd::Uint64x2::convert_to_float32, map1n<uint64>(to_float32, 4))
        test_uint64x4_convert_to_float32(t, archsimd::Uint64x4::convert_to_float32, map1<uint64>(to_float32))
        test_uint64x8_convert_to_float32(t, archsimd::Uint64x8::convert_to_float32, map1<uint64>(to_float32))
        test_uint32x4_convert_to_float64(t, archsimd::Uint32x4::convert_to_float64, map1<uint32>(to_float64))
        test_uint32x8_convert_to_float64(t, archsimd::Uint32x8::convert_to_float64, map1<uint32>(to_float64))
        test_uint64x2_convert_to_float64(t, archsimd::Uint64x2::convert_to_float64, map1<uint64>(to_float64))
        test_uint64x4_convert_to_float64(t, archsimd::Uint64x4::convert_to_float64, map1<uint64>(to_float64))
        test_uint64x8_convert_to_float64(t, archsimd::Uint64x8::convert_to_float64, map1<uint64>(to_float64))
    }
}

export function test_extend(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int8x16_convert_to_int16(t, archsimd::Int8x16::extend_to_int16, map1<int8>(to_int16))
        test_int16x8_convert_to_int32(t, archsimd::Int16x8::extend_to_int32, map1<int16>(to_int32))
        test_int32x4_convert_to_int64(t, archsimd::Int32x4::extend_to_int64, map1<int32>(to_int64))
        test_uint8x16_convert_to_uint16(t, archsimd::Uint8x16::extend_to_uint16, map1<uint8>(to_uint16))
        test_uint16x8_convert_to_uint32(t, archsimd::Uint16x8::extend_to_uint32, map1<uint16>(to_uint32))
        test_uint32x4_convert_to_uint64(t, archsimd::Uint32x4::extend_to_uint64, map1<uint32>(to_uint64))
    }
    if archsimd::x86.avx512() {
        test_int8x32_convert_to_int16(t, archsimd::Int8x32::extend_to_int16, map1<int8>(to_int16))
        test_int8x16_convert_to_int32(t, archsimd::Int8x16::extend_to_int32, map1<int8>(to_int32))
        test_int16x16_convert_to_int32(t, archsimd::Int16x16::extend_to_int32, map1<int16>(to_int32))
        test_int16x8_convert_to_int64(t, archsimd::Int16x8::extend_to_int64, map1<int16>(to_int64))
        test_int32x8_convert_to_int64(t, archsimd::Int32x8::extend_to_int64, map1<int32>(to_int64))
        test_uint8x32_convert_to_uint16(t, archsimd::Uint8x32::extend_to_uint16, map1<uint8>(to_uint16))
        test_uint8x16_convert_to_uint32(t, archsimd::Uint8x16::extend_to_uint32, map1<uint8>(to_uint32))
        test_uint16x16_convert_to_uint32(t, archsimd::Uint16x16::extend_to_uint32, map1<uint16>(to_uint32))
        test_uint16x8_convert_to_uint64(t, archsimd::Uint16x8::extend_to_uint64, map1<uint16>(to_uint64))
        test_uint32x8_convert_to_uint64(t, archsimd::Uint32x8::extend_to_uint64, map1<uint32>(to_uint64))
    }
}

export function test_extend_lo(t: &testing::T) {
    test_int8x16_convert_lo_to_int64x2(t, archsimd::Int8x16::extend_lo2_to_int64, map1n<int8>(to_int64, 2))
    test_int16x8_convert_lo_to_int64x2(t, archsimd::Int16x8::extend_lo2_to_int64, map1n<int16>(to_int64, 2))
    test_int32x4_convert_lo_to_int64x2(t, archsimd::Int32x4::extend_lo2_to_int64, map1n<int32>(to_int64, 2))
    test_uint8x16_convert_lo_to_uint64x2(t, archsimd::Uint8x16::extend_lo2_to_uint64, map1n<uint8>(to_uint64, 2))
    test_uint16x8_convert_lo_to_uint64x2(t, archsimd::Uint16x8::extend_lo2_to_uint64, map1n<uint16>(to_uint64, 2))
    test_uint32x4_convert_lo_to_uint64x2(t, archsimd::Uint32x4::extend_lo2_to_uint64, map1n<uint32>(to_uint64, 2))
    test_int8x16_convert_lo_to_int32x4(t, archsimd::Int8x16::extend_lo4_to_int32, map1n<int8>(to_int32, 4))
    test_int16x8_convert_lo_to_int32x4(t, archsimd::Int16x8::extend_lo4_to_int32, map1n<int16>(to_int32, 4))
    test_uint8x16_convert_lo_to_uint32x4(t, archsimd::Uint8x16::extend_lo4_to_uint32, map1n<uint8>(to_uint32, 4))
    test_uint16x8_convert_lo_to_uint32x4(t, archsimd::Uint16x8::extend_lo4_to_uint32, map1n<uint16>(to_uint32, 4))
    test_int8x16_convert_lo_to_int16x8(t, archsimd::Int8x16::extend_lo8_to_int16, map1n<int8>(to_int16, 8))
    test_uint8x16_convert_lo_to_uint16x8(t, archsimd::Uint8x16::extend_lo8_to_uint16, map1n<uint8>(to_uint16, 8))
    if archsimd::x86.avx2() {
        test_int8x16_convert_lo_to_int64x4(t, archsimd::Int8x16::extend_lo4_to_int64, map1n<int8>(to_int64, 4))
        test_int16x8_convert_lo_to_int64x4(t, archsimd::Int16x8::extend_lo4_to_int64, map1n<int16>(to_int64, 4))
        test_uint8x16_convert_lo_to_uint64x4(t, archsimd::Uint8x16::extend_lo4_to_uint64, map1n<uint8>(to_uint64, 4))
        test_uint16x8_convert_lo_to_uint64x4(t, archsimd::Uint16x8::extend_lo4_to_uint64, map1n<uint16>(to_uint64, 4))
        test_int8x16_convert_lo_to_int32x8(t, archsimd::Int8x16::extend_lo8_to_int32, map1n<int8>(to_int32, 8))
        test_uint8x16_convert_lo_to_uint32x8(t, archsimd::Uint8x16::extend_lo8_to_uint32, map1n<uint8>(to_uint32, 8))
    }
    if archsimd::x86.avx512() {
        test_int8x16_convert_to_int64(t, archsimd::Int8x16::extend_lo8_to_int64, map1n<int8>(to_int64, 8))
        test_uint8x16_convert_to_uint64(t, archsimd::Uint8x16::extend_lo8_to_uint64, map1n<uint8>(to_uint64, 8))
    }
}

export function test_truncate(t: &testing::T) {
    if archsimd::x86.avx512() {
        test_int16x8_convert_to_int8(t, archsimd::Int16x8::trunc_to_int8, map1n<int16>(to_int8, 16))
        test_int16x16_convert_to_int8(t, archsimd::Int16x16::trunc_to_int8, map1<int16>(to_int8))
        test_int16x32_convert_to_int8(t, archsimd::Int16x32::trunc_to_int8, map1<int16>(to_int8))
        test_int32x4_convert_to_int8(t, archsimd::Int32x4::trunc_to_int8, map1n<int32>(to_int8, 16))
        test_int32x8_convert_to_int8(t, archsimd::Int32x8::trunc_to_int8, map1n<int32>(to_int8, 16))
        test_int32x16_convert_to_int8(t, archsimd::Int32x16::trunc_to_int8, map1<int32>(to_int8))
        test_int64x2_convert_to_int8(t, archsimd::Int64x2::trunc_to_int8, map1n<int64>(to_int8, 16))
        test_int64x4_convert_to_int8(t, archsimd::Int64x4::trunc_to_int8, map1n<int64>(to_int8, 16))
        test_int64x8_convert_to_int8(t, archsimd::Int64x8::trunc_to_int8, map1n<int64>(to_int8, 16))
        test_int32x4_convert_to_int16(t, archsimd::Int32x4::trunc_to_int16, map1n<int32>(to_int16, 8))
        test_int32x8_convert_to_int16(t, archsimd::Int32x8::trunc_to_int16, map1<int32>(to_int16))
        test_int32x16_convert_to_int16(t, archsimd::Int32x16::trunc_to_int16, map1<int32>(to_int16))
        test_int64x2_convert_to_int16(t, archsimd::Int64x2::trunc_to_int16, map1n<int64>(to_int16, 8))
        test_int64x4_convert_to_int16(t, archsimd::Int64x4::trunc_to_int16, map1n<int64>(to_int16, 8))
        test_int64x8_convert_to_int16(t, archsimd::Int64x8::trunc_to_int16, map1<int64>(to_int16))
        test_int64x2_convert_to_int32(t, archsimd::Int64x2::trunc_to_int32, map1n<int64>(to_int32, 4))
        test_int64x4_convert_to_int32(t, archsimd::Int64x4::trunc_to_int32, map1<int64>(to_int32))
        test_int64x8_convert_to_int32(t, archsimd::Int64x8::trunc_to_int32, map1<int64>(to_int32))
        test_uint16x8_convert_to_uint8(t, archsimd::Uint16x8::trunc_to_uint8, map1n<uint16>(to_uint8, 16))
        test_uint16x16_convert_to_uint8(t, archsimd::Uint16x16::trunc_to_uint8, map1<uint16>(to_uint8))
        test_uint16x32_convert_to_uint8(t, archsimd::Uint16x32::trunc_to_uint8, map1<uint16>(to_uint8))
        test_uint32x4_convert_to_uint8(t, archsimd::Uint32x4::trunc_to_uint8, map1n<uint32>(to_uint8, 16))
        test_uint32x8_convert_to_uint8(t, archsimd::Uint32x8::trunc_to_uint8, map1n<uint32>(to_uint8, 16))
        test_uint32x16_convert_to_uint8(t, archsimd::Uint32x16::trunc_to_uint8, map1<uint32>(to_uint8))
        test_uint64x2_convert_to_uint8(t, archsimd::Uint64x2::trunc_to_uint8, map1n<uint64>(to_uint8, 16))
        test_uint64x4_convert_to_uint8(t, archsimd::Uint64x4::trunc_to_uint8, map1n<uint64>(to_uint8, 16))
        test_uint64x8_convert_to_uint8(t, archsimd::Uint64x8::trunc_to_uint8, map1n<uint64>(to_uint8, 16))
        test_uint32x4_convert_to_uint16(t, archsimd::Uint32x4::trunc_to_uint16, map1n<uint32>(to_uint16, 8))
        test_uint32x8_convert_to_uint16(t, archsimd::Uint32x8::trunc_to_uint16, map1<uint32>(to_uint16))
        test_uint32x16_convert_to_uint16(t, archsimd::Uint32x16::trunc_to_uint16, map1<uint32>(to_uint16))
        test_uint64x2_convert_to_uint16(t, archsimd::Uint64x2::trunc_to_uint16, map1n<uint64>(to_uint16, 8))
        test_uint64x4_convert_to_uint16(t, archsimd::Uint64x4::trunc_to_uint16, map1n<uint64>(to_uint16, 8))
        test_uint64x8_convert_to_uint16(t, archsimd::Uint64x8::trunc_to_uint16, map1<uint64>(to_uint16))
        test_uint64x2_convert_to_uint32(t, archsimd::Uint64x2::trunc_to_uint32, map1n<uint64>(to_uint32, 4))
        test_uint64x4_convert_to_uint32(t, archsimd::Uint64x4::trunc_to_uint32, map1<uint64>(to_uint32))
        test_uint64x8_convert_to_uint32(t, archsimd::Uint64x8::trunc_to_uint32, map1<uint64>(to_uint32))
    }
}

export function test_saturate(t: &testing::T) {
    if archsimd::x86.avx512() {
        test_int16x8_convert_to_int8(t, archsimd::Int16x8::saturate_to_int8, map1n<int16>(sat_to_int8, 16))
        test_int16x16_convert_to_int8(t, archsimd::Int16x16::saturate_to_int8, map1<int16>(sat_to_int8))
        test_int16x32_convert_to_int8(t, archsimd::Int16x32::saturate_to_int8, map1<int16>(sat_to_int8))
        test_int32x4_convert_to_int8(t, archsimd::Int32x4::saturate_to_int8, map1n<int32>(sat_to_int8, 16))
        test_int32x8_convert_to_int8(t, archsimd::Int32x8::saturate_to_int8, map1n<int32>(sat_to_int8, 16))
        test_int32x16_convert_to_int8(t, archsimd::Int32x16::saturate_to_int8, map1<int32>(sat_to_int8))
        test_int64x2_convert_to_int8(t, archsimd::Int64x2::saturate_to_int8, map1n<int64>(sat_to_int8, 16))
        test_int64x4_convert_to_int8(t, archsimd::Int64x4::saturate_to_int8, map1n<int64>(sat_to_int8, 16))
        test_int64x8_convert_to_int8(t, archsimd::Int64x8::saturate_to_int8, map1n<int64>(sat_to_int8, 16))
        test_int32x4_convert_to_int16(t, archsimd::Int32x4::saturate_to_int16, map1n<int32>(sat_to_int16, 8))
        test_int32x8_convert_to_int16(t, archsimd::Int32x8::saturate_to_int16, map1<int32>(sat_to_int16))
        test_int32x16_convert_to_int16(t, archsimd::Int32x16::saturate_to_int16, map1<int32>(sat_to_int16))
        test_int64x2_convert_to_int16(t, archsimd::Int64x2::saturate_to_int16, map1n<int64>(sat_to_int16, 8))
        test_int64x4_convert_to_int16(t, archsimd::Int64x4::saturate_to_int16, map1n<int64>(sat_to_int16, 8))
        test_int64x8_convert_to_int16(t, archsimd::Int64x8::saturate_to_int16, map1<int64>(sat_to_int16))
        test_int64x2_convert_to_int32(t, archsimd::Int64x2::saturate_to_int32, map1n<int64>(sat_to_int32, 4))
        test_int64x4_convert_to_int32(t, archsimd::Int64x4::saturate_to_int32, map1<int64>(sat_to_int32))
        test_int64x8_convert_to_int32(t, archsimd::Int64x8::saturate_to_int32, map1<int64>(sat_to_int32))
        test_uint16x8_convert_to_uint8(t, archsimd::Uint16x8::saturate_to_uint8, map1n<uint16>(sat_to_uint8, 16))
        test_uint16x16_convert_to_uint8(t, archsimd::Uint16x16::saturate_to_uint8, map1<uint16>(sat_to_uint8))
        test_uint16x32_convert_to_uint8(t, archsimd::Uint16x32::saturate_to_uint8, map1<uint16>(sat_to_uint8))
        test_uint32x4_convert_to_uint8(t, archsimd::Uint32x4::saturate_to_uint8, map1n<uint32>(sat_to_uint8, 16))
        test_uint32x8_convert_to_uint8(t, archsimd::Uint32x8::saturate_to_uint8, map1n<uint32>(sat_to_uint8, 16))
        test_uint32x16_convert_to_uint8(t, archsimd::Uint32x16::saturate_to_uint8, map1<uint32>(sat_to_uint8))
        test_uint64x2_convert_to_uint8(t, archsimd::Uint64x2::saturate_to_uint8, map1n<uint64>(sat_to_uint8, 16))
        test_uint64x4_convert_to_uint8(t, archsimd::Uint64x4::saturate_to_uint8, map1n<uint64>(sat_to_uint8, 16))
        test_uint64x8_convert_to_uint8(t, archsimd::Uint64x8::saturate_to_uint8, map1n<uint64>(sat_to_uint8, 16))
        test_uint32x4_convert_to_uint16(t, archsimd::Uint32x4::saturate_to_uint16, map1n<uint32>(sat_to_uint16, 8))
        test_uint32x8_convert_to_uint16(t, archsimd::Uint32x8::saturate_to_uint16, map1<uint32>(sat_to_uint16))
        test_uint32x16_convert_to_uint16(t, archsimd::Uint32x16::saturate_to_uint16, map1<uint32>(sat_to_uint16))
        test_uint64x2_convert_to_uint16(t, archsimd::Uint64x2::saturate_to_uint16, map1n<uint64>(sat_to_uint16, 8))
        test_uint64x4_convert_to_uint16(t, archsimd::Uint64x4::saturate_to_uint16, map1n<uint64>(sat_to_uint16, 8))
        test_uint64x8_convert_to_uint16(t, archsimd::Uint64x8::saturate_to_uint16, map1<uint64>(sat_to_uint16))
        test_uint64x2_convert_to_uint32(t, archsimd::Uint64x2::saturate_to_uint32, map1n<uint64>(sat_to_uint32, 4))
        test_uint64x4_convert_to_uint32(t, archsimd::Uint64x4::saturate_to_uint32, map1<uint64>(sat_to_uint32))
        test_uint64x8_convert_to_uint32(t, archsimd::Uint64x8::saturate_to_uint32, map1<uint64>(sat_to_uint32))
    }
}

export function test_ones_count_amd64(t: &testing::T) {
    if archsimd::x86.avx512_bitalg() {
        test_int16x8_unary(t, archsimd::Int16x8::ones_count, map1<int16>(ones_count))
        test_uint16x8_unary(t, archsimd::Uint16x8::ones_count, map1<uint16>(ones_count))
        test_int8x32_unary(t, archsimd::Int8x32::ones_count, map1<int8>(ones_count))
        test_uint8x32_unary(t, archsimd::Uint8x32::ones_count, map1<uint8>(ones_count))
        test_int16x16_unary(t, archsimd::Int16x16::ones_count, map1<int16>(ones_count))
        test_uint16x16_unary(t, archsimd::Uint16x16::ones_count, map1<uint16>(ones_count))
        test_int8x64_unary(t, archsimd::Int8x64::ones_count, map1<int8>(ones_count))
        test_uint8x64_unary(t, archsimd::Uint8x64::ones_count, map1<uint8>(ones_count))
        test_int16x32_unary(t, archsimd::Int16x32::ones_count, map1<int16>(ones_count))
        test_uint16x32_unary(t, archsimd::Uint16x32::ones_count, map1<uint16>(ones_count))
    }
    if archsimd::x86.avx512_vpopcntdq() {
        test_int32x4_unary(t, archsimd::Int32x4::ones_count, map1<int32>(ones_count))
        test_uint32x4_unary(t, archsimd::Uint32x4::ones_count, map1<uint32>(ones_count))
        test_int64x2_unary(t, archsimd::Int64x2::ones_count, map1<int64>(ones_count))
        test_uint64x2_unary(t, archsimd::Uint64x2::ones_count, map1<uint64>(ones_count))
        test_int32x8_unary(t, archsimd::Int32x8::ones_count, map1<int32>(ones_count))
        test_uint32x8_unary(t, archsimd::Uint32x8::ones_count, map1<uint32>(ones_count))
        test_int64x4_unary(t, archsimd::Int64x4::ones_count, map1<int64>(ones_count))
        test_uint64x4_unary(t, archsimd::Uint64x4::ones_count, map1<uint64>(ones_count))
        test_int32x16_unary(t, archsimd::Int32x16::ones_count, map1<int32>(ones_count))
        test_uint32x16_unary(t, archsimd::Uint32x16::ones_count, map1<uint32>(ones_count))
        test_int64x8_unary(t, archsimd::Int64x8::ones_count, map1<int64>(ones_count))
        test_uint64x8_unary(t, archsimd::Uint64x8::ones_count, map1<uint64>(ones_count))
    }
}
