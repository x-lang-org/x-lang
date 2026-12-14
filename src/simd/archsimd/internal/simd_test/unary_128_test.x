// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/unary_128_test.go
module simd_test

import runtime
import simd.archsimd
import testing

export function test_ceil(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::ceil, ceil_slice<float32>)
    test_float64x2_unary(t, archsimd::Float64x2::ceil, ceil_slice<float>)
}

export function test_floor(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::floor, floor_slice<float32>)
    test_float64x2_unary(t, archsimd::Float64x2::floor, floor_slice<float>)
}

export function test_trunc(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::trunc, trunc_slice<float32>)
    test_float64x2_unary(t, archsimd::Float64x2::trunc, trunc_slice<float>)
}

export function test_round(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::round, round_slice<float32>)
    test_float64x2_unary(t, archsimd::Float64x2::round, round_slice<float>)
}

export function test_sqrt(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::sqrt, sqrt_slice<float32>)
    test_float64x2_unary(t, archsimd::Float64x2::sqrt, sqrt_slice<float>)
}

export function test_not(t: &testing::T) {
    test_int8x16_unary(t, archsimd::Int8x16::not, map1<int8>(negate))
    test_int32x4_unary(t, archsimd::Int32x4::not, map1<int32>(negate))
    test_int64x2_unary(t, archsimd::Int64x2::not, map1<int64>(negate))
}

export function test_abs(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::abs, map1<float32>(abs))
    test_float64x2_unary(t, archsimd::Float64x2::abs, map1<float>(abs))
    test_int8x16_unary(t, archsimd::Int8x16::abs, map1<int8>(abs))
    test_int16x8_unary(t, archsimd::Int16x8::abs, map1<int16>(abs))
    test_int32x4_unary(t, archsimd::Int32x4::abs, map1<int32>(abs))
    if runtime::GOARCH != "amd64" or archsimd::x86.avx512() {
        test_int64x2_unary(t, archsimd::Int64x2::abs, map1<int64>(abs))
    }
}

export function test_neg(t: &testing::T) {
    test_float32x4_unary(t, archsimd::Float32x4::neg, map1<float32>(neg))
    test_float64x2_unary(t, archsimd::Float64x2::neg, map1<float>(neg))
    test_int8x16_unary(t, archsimd::Int8x16::neg, map1<int8>(neg))
    test_int16x8_unary(t, archsimd::Int16x8::neg, map1<int16>(neg))
    test_int32x4_unary(t, archsimd::Int32x4::neg, map1<int32>(neg))
    test_int64x2_unary(t, archsimd::Int64x2::neg, map1<int64>(neg))
}

export function test_ones_count(mutable t: &testing::T) {
    if runtime::GOARCH == "amd64" and not archsimd::x86.avx512_bitalg() {
        t.skip("OnesCount on 128-bit 8-bit vectors on amd64 requires AVX512BITALG")
    }
    test_int8x16_unary(t, archsimd::Int8x16::ones_count, map1<int8>(ones_count))
    test_uint8x16_unary(t, archsimd::Uint8x16::ones_count, map1<uint8>(ones_count))
}
