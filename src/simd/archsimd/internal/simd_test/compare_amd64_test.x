// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/compare_amd64_test.go
module simd_test

import simd.archsimd
import testing

export function test_less_amd64(t: &testing::T) {
    test_float32x8_compare(t, archsimd::Float32x8::less, less_slice<float32>)
    test_float64x4_compare(t, archsimd::Float64x4::less, less_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_compare(t, archsimd::Int16x16::less, less_slice<int16>)
        test_int32x8_compare(t, archsimd::Int32x8::less, less_slice<int32>)
        test_int64x4_compare(t, archsimd::Int64x4::less, less_slice<int64>)
        test_int8x32_compare(t, archsimd::Int8x32::less, less_slice<int8>)
        test_uint16x16_compare(t, archsimd::Uint16x16::less, less_slice<uint16>)
        test_uint32x8_compare(t, archsimd::Uint32x8::less, less_slice<uint32>)
        test_uint64x4_compare(t, archsimd::Uint64x4::less, less_slice<uint64>)
        test_uint8x32_compare(t, archsimd::Uint8x32::less, less_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_uint16x16_compare(t, archsimd::Uint16x16::less, less_slice<uint16>)
        test_uint16x8_compare(t, archsimd::Uint16x8::less, less_slice<uint16>)
        test_uint32x4_compare(t, archsimd::Uint32x4::less, less_slice<uint32>)
        test_uint32x8_compare(t, archsimd::Uint32x8::less, less_slice<uint32>)
        test_uint64x2_compare(t, archsimd::Uint64x2::less, less_slice<uint64>)
        test_uint64x4_compare(t, archsimd::Uint64x4::less, less_slice<uint64>)
        test_uint8x16_compare(t, archsimd::Uint8x16::less, less_slice<uint8>)
        test_uint8x32_compare(t, archsimd::Uint8x32::less, less_slice<uint8>)
        test_float32x16_compare(t, archsimd::Float32x16::less, less_slice<float32>)
        test_float64x8_compare(t, archsimd::Float64x8::less, less_slice<float>)
        test_int8x64_compare(t, archsimd::Int8x64::less, less_slice<int8>)
        test_int16x32_compare(t, archsimd::Int16x32::less, less_slice<int16>)
        test_int32x16_compare(t, archsimd::Int32x16::less, less_slice<int32>)
        test_int64x8_compare(t, archsimd::Int64x8::less, less_slice<int64>)
        test_uint8x64_compare(t, archsimd::Uint8x64::less, less_slice<uint8>)
        test_uint16x32_compare(t, archsimd::Uint16x32::less, less_slice<uint16>)
        test_uint32x16_compare(t, archsimd::Uint32x16::less, less_slice<uint32>)
        test_uint64x8_compare(t, archsimd::Uint64x8::less, less_slice<uint64>)
    }
}

export function test_less_equal_amd64(t: &testing::T) {
    test_float32x8_compare(t, archsimd::Float32x8::less_equal, less_equal_slice<float32>)
    test_float64x4_compare(t, archsimd::Float64x4::less_equal, less_equal_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_compare(t, archsimd::Int16x16::less_equal, less_equal_slice<int16>)
        test_int32x8_compare(t, archsimd::Int32x8::less_equal, less_equal_slice<int32>)
        test_int64x4_compare(t, archsimd::Int64x4::less_equal, less_equal_slice<int64>)
        test_int8x32_compare(t, archsimd::Int8x32::less_equal, less_equal_slice<int8>)
        test_uint16x16_compare(t, archsimd::Uint16x16::less_equal, less_equal_slice<uint16>)
        test_uint32x8_compare(t, archsimd::Uint32x8::less_equal, less_equal_slice<uint32>)
        test_uint64x4_compare(t, archsimd::Uint64x4::less_equal, less_equal_slice<uint64>)
        test_uint8x32_compare(t, archsimd::Uint8x32::less_equal, less_equal_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_compare(t, archsimd::Float32x16::less_equal, less_equal_slice<float32>)
        test_float64x8_compare(t, archsimd::Float64x8::less_equal, less_equal_slice<float>)
        test_int8x64_compare(t, archsimd::Int8x64::less_equal, less_equal_slice<int8>)
        test_int16x32_compare(t, archsimd::Int16x32::less_equal, less_equal_slice<int16>)
        test_int32x16_compare(t, archsimd::Int32x16::less_equal, less_equal_slice<int32>)
        test_int64x8_compare(t, archsimd::Int64x8::less_equal, less_equal_slice<int64>)
        test_uint8x64_compare(t, archsimd::Uint8x64::less_equal, less_equal_slice<uint8>)
        test_uint16x32_compare(t, archsimd::Uint16x32::less_equal, less_equal_slice<uint16>)
        test_uint32x16_compare(t, archsimd::Uint32x16::less_equal, less_equal_slice<uint32>)
        test_uint64x8_compare(t, archsimd::Uint64x8::less_equal, less_equal_slice<uint64>)
    }
}

export function test_greater_amd64(t: &testing::T) {
    test_float32x8_compare(t, archsimd::Float32x8::greater, greater_slice<float32>)
    test_float64x4_compare(t, archsimd::Float64x4::greater, greater_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_compare(t, archsimd::Int16x16::greater, greater_slice<int16>)
        test_int32x8_compare(t, archsimd::Int32x8::greater, greater_slice<int32>)
        test_int64x4_compare(t, archsimd::Int64x4::greater, greater_slice<int64>)
        test_int8x32_compare(t, archsimd::Int8x32::greater, greater_slice<int8>)
        test_uint16x16_compare(t, archsimd::Uint16x16::greater, greater_slice<uint16>)
        test_uint32x8_compare(t, archsimd::Uint32x8::greater, greater_slice<uint32>)
        test_uint64x4_compare(t, archsimd::Uint64x4::greater, greater_slice<uint64>)
        test_uint8x32_compare(t, archsimd::Uint8x32::greater, greater_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_compare(t, archsimd::Float32x16::greater, greater_slice<float32>)
        test_float64x8_compare(t, archsimd::Float64x8::greater, greater_slice<float>)
        test_int8x64_compare(t, archsimd::Int8x64::greater, greater_slice<int8>)
        test_int16x32_compare(t, archsimd::Int16x32::greater, greater_slice<int16>)
        test_int32x16_compare(t, archsimd::Int32x16::greater, greater_slice<int32>)
        test_int64x8_compare(t, archsimd::Int64x8::greater, greater_slice<int64>)
        test_uint8x64_compare(t, archsimd::Uint8x64::greater, greater_slice<uint8>)
        test_uint16x32_compare(t, archsimd::Uint16x32::greater, greater_slice<uint16>)
        test_uint32x16_compare(t, archsimd::Uint32x16::greater, greater_slice<uint32>)
        test_uint64x8_compare(t, archsimd::Uint64x8::greater, greater_slice<uint64>)
    }
}

export function test_greater_equal_amd64(t: &testing::T) {
    test_float32x8_compare(t, archsimd::Float32x8::greater_equal, greater_equal_slice<float32>)
    test_float64x4_compare(t, archsimd::Float64x4::greater_equal, greater_equal_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_compare(t, archsimd::Int16x16::greater_equal, greater_equal_slice<int16>)
        test_int32x8_compare(t, archsimd::Int32x8::greater_equal, greater_equal_slice<int32>)
        test_int64x4_compare(t, archsimd::Int64x4::greater_equal, greater_equal_slice<int64>)
        test_int8x32_compare(t, archsimd::Int8x32::greater_equal, greater_equal_slice<int8>)
        test_uint16x16_compare(t, archsimd::Uint16x16::greater_equal, greater_equal_slice<uint16>)
        test_uint32x8_compare(t, archsimd::Uint32x8::greater_equal, greater_equal_slice<uint32>)
        test_uint64x4_compare(t, archsimd::Uint64x4::greater_equal, greater_equal_slice<uint64>)
        test_uint8x32_compare(t, archsimd::Uint8x32::greater_equal, greater_equal_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_compare(t, archsimd::Float32x16::greater_equal, greater_equal_slice<float32>)
        test_float64x8_compare(t, archsimd::Float64x8::greater_equal, greater_equal_slice<float>)
        test_int8x64_compare(t, archsimd::Int8x64::greater_equal, greater_equal_slice<int8>)
        test_int16x32_compare(t, archsimd::Int16x32::greater_equal, greater_equal_slice<int16>)
        test_int32x16_compare(t, archsimd::Int32x16::greater_equal, greater_equal_slice<int32>)
        test_int64x8_compare(t, archsimd::Int64x8::greater_equal, greater_equal_slice<int64>)
        test_uint8x64_compare(t, archsimd::Uint8x64::greater_equal, greater_equal_slice<uint8>)
        test_uint16x32_compare(t, archsimd::Uint16x32::greater_equal, greater_equal_slice<uint16>)
        test_uint32x16_compare(t, archsimd::Uint32x16::greater_equal, greater_equal_slice<uint32>)
        test_uint64x8_compare(t, archsimd::Uint64x8::greater_equal, greater_equal_slice<uint64>)
    }
}

export function test_equal_amd64(t: &testing::T) {
    test_float32x8_compare(t, archsimd::Float32x8::equal, equal_slice<float32>)
    test_float64x4_compare(t, archsimd::Float64x4::equal, equal_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_compare(t, archsimd::Int16x16::equal, equal_slice<int16>)
        test_int32x8_compare(t, archsimd::Int32x8::equal, equal_slice<int32>)
        test_int64x4_compare(t, archsimd::Int64x4::equal, equal_slice<int64>)
        test_int8x32_compare(t, archsimd::Int8x32::equal, equal_slice<int8>)
        test_uint16x16_compare(t, archsimd::Uint16x16::equal, equal_slice<uint16>)
        test_uint32x8_compare(t, archsimd::Uint32x8::equal, equal_slice<uint32>)
        test_uint64x4_compare(t, archsimd::Uint64x4::equal, equal_slice<uint64>)
        test_uint8x32_compare(t, archsimd::Uint8x32::equal, equal_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_compare(t, archsimd::Float32x16::equal, equal_slice<float32>)
        test_float64x8_compare(t, archsimd::Float64x8::equal, equal_slice<float>)
        test_int8x64_compare(t, archsimd::Int8x64::equal, equal_slice<int8>)
        test_int16x32_compare(t, archsimd::Int16x32::equal, equal_slice<int16>)
        test_int32x16_compare(t, archsimd::Int32x16::equal, equal_slice<int32>)
        test_int64x8_compare(t, archsimd::Int64x8::equal, equal_slice<int64>)
        test_uint8x64_compare(t, archsimd::Uint8x64::equal, equal_slice<uint8>)
        test_uint16x32_compare(t, archsimd::Uint16x32::equal, equal_slice<uint16>)
        test_uint32x16_compare(t, archsimd::Uint32x16::equal, equal_slice<uint32>)
        test_uint64x8_compare(t, archsimd::Uint64x8::equal, equal_slice<uint64>)
    }
}

export function test_not_equal_amd64(t: &testing::T) {
    test_float32x8_compare(t, archsimd::Float32x8::not_equal, not_equal_slice<float32>)
    test_float64x4_compare(t, archsimd::Float64x4::not_equal, not_equal_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_compare(t, archsimd::Int16x16::not_equal, not_equal_slice<int16>)
        test_int32x8_compare(t, archsimd::Int32x8::not_equal, not_equal_slice<int32>)
        test_int64x4_compare(t, archsimd::Int64x4::not_equal, not_equal_slice<int64>)
        test_int8x32_compare(t, archsimd::Int8x32::not_equal, not_equal_slice<int8>)
        test_uint16x16_compare(t, archsimd::Uint16x16::not_equal, not_equal_slice<uint16>)
        test_uint32x8_compare(t, archsimd::Uint32x8::not_equal, not_equal_slice<uint32>)
        test_uint64x4_compare(t, archsimd::Uint64x4::not_equal, not_equal_slice<uint64>)
        test_uint8x32_compare(t, archsimd::Uint8x32::not_equal, not_equal_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_compare(t, archsimd::Float32x16::not_equal, not_equal_slice<float32>)
        test_float64x8_compare(t, archsimd::Float64x8::not_equal, not_equal_slice<float>)
        test_int8x64_compare(t, archsimd::Int8x64::not_equal, not_equal_slice<int8>)
        test_int16x32_compare(t, archsimd::Int16x32::not_equal, not_equal_slice<int16>)
        test_int32x16_compare(t, archsimd::Int32x16::not_equal, not_equal_slice<int32>)
        test_int64x8_compare(t, archsimd::Int64x8::not_equal, not_equal_slice<int64>)
        test_uint8x64_compare(t, archsimd::Uint8x64::not_equal, not_equal_slice<uint8>)
        test_uint16x32_compare(t, archsimd::Uint16x32::not_equal, not_equal_slice<uint16>)
        test_uint32x16_compare(t, archsimd::Uint32x16::not_equal, not_equal_slice<uint32>)
        test_uint64x8_compare(t, archsimd::Uint64x8::not_equal, not_equal_slice<uint64>)
    }
}

export function test_is_nan(t: &testing::T) {
    test_float32x4_unary_compare(t, archsimd::Float32x4::is_nan, is_nan_slice<float32>)
    test_float32x8_unary_compare(t, archsimd::Float32x8::is_nan, is_nan_slice<float32>)
    test_float64x2_unary_compare(t, archsimd::Float64x2::is_nan, is_nan_slice<float>)
    test_float64x4_unary_compare(t, archsimd::Float64x4::is_nan, is_nan_slice<float>)
    if archsimd::x86.avx512() {
        test_float32x16_unary_compare(t, archsimd::Float32x16::is_nan, is_nan_slice<float32>)
        test_float64x8_unary_compare(t, archsimd::Float64x8::is_nan, is_nan_slice<float>)
    }
    let want32 = map_compare(function(x: float32, y: float32) -> boolean {
        return x != x or y != y
    })
    let want64 = map_compare(function(x: float, y: float) -> boolean {
        return x != x or y != y
    })
    test_float32x4_compare(t, function(x: archsimd::Float32x4, y: archsimd::Float32x4) -> archsimd::Mask32x4 {
        return x.is_nan().or(y.is_nan())
    }, want32)
    test_float64x2_compare(t, function(x: archsimd::Float64x2, y: archsimd::Float64x2) -> archsimd::Mask64x2 {
        return x.is_nan().or(y.is_nan())
    }, want64)
    if archsimd::x86.avx2() {
        test_float32x8_compare(t, function(x: archsimd::Float32x8, y: archsimd::Float32x8) -> archsimd::Mask32x8 {
            return x.is_nan().or(y.is_nan())
        }, want32)
        test_float64x4_compare(t, function(x: archsimd::Float64x4, y: archsimd::Float64x4) -> archsimd::Mask64x4 {
            return x.is_nan().or(y.is_nan())
        }, want64)
    }
    if archsimd::x86.avx512() {
        test_float32x16_compare(t, function(x: archsimd::Float32x16, y: archsimd::Float32x16) -> archsimd::Mask32x16 {
            return x.is_nan().or(y.is_nan())
        }, want32)
        test_float64x8_compare(t, function(x: archsimd::Float64x8, y: archsimd::Float64x8) -> archsimd::Mask64x8 {
            return x.is_nan().or(y.is_nan())
        }, want64)
    }
}
