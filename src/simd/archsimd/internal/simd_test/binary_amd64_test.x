// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/binary_amd64_test.go
module simd_test

import simd.archsimd
import testing

export function test_add_amd64(t: &testing::T) {
    test_float32x8_binary(t, archsimd::Float32x8::add, add_slice<float32>)
    test_float64x4_binary(t, archsimd::Float64x4::add, add_slice<float>)
    if archsimd::x86.avx2() {
        test_uint16x16_binary(t, archsimd::Uint16x16::add, add_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::add, add_slice<uint32>)
        test_uint64x4_binary(t, archsimd::Uint64x4::add, add_slice<uint64>)
        test_uint8x32_binary(t, archsimd::Uint8x32::add, add_slice<uint8>)
    }
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::add, add_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::add, add_slice<int32>)
        test_int64x4_binary(t, archsimd::Int64x4::add, add_slice<int64>)
        test_int8x32_binary(t, archsimd::Int8x32::add, add_slice<int8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_binary(t, archsimd::Float32x16::add, add_slice<float32>)
        test_float64x8_binary(t, archsimd::Float64x8::add, add_slice<float>)
        test_int8x64_binary(t, archsimd::Int8x64::add, add_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::add, add_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::add, add_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::add, add_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::add, add_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::add, add_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::add, add_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::add, add_slice<uint64>)
    }
}

export function test_sub_amd64(t: &testing::T) {
    test_float32x8_binary(t, archsimd::Float32x8::sub, sub_slice<float32>)
    test_float64x4_binary(t, archsimd::Float64x4::sub, sub_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::sub, sub_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::sub, sub_slice<int32>)
        test_int64x4_binary(t, archsimd::Int64x4::sub, sub_slice<int64>)
        test_int8x32_binary(t, archsimd::Int8x32::sub, sub_slice<int8>)
    }
    if archsimd::x86.avx2() {
        test_uint16x16_binary(t, archsimd::Uint16x16::sub, sub_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::sub, sub_slice<uint32>)
        test_uint64x4_binary(t, archsimd::Uint64x4::sub, sub_slice<uint64>)
        test_uint8x32_binary(t, archsimd::Uint8x32::sub, sub_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_float32x16_binary(t, archsimd::Float32x16::sub, sub_slice<float32>)
        test_float64x8_binary(t, archsimd::Float64x8::sub, sub_slice<float>)
        test_int8x64_binary(t, archsimd::Int8x64::sub, sub_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::sub, sub_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::sub, sub_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::sub, sub_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::sub, sub_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::sub, sub_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::sub, sub_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::sub, sub_slice<uint64>)
    }
}

export function test_max_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::max, max_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::max, max_slice<int32>)
        test_int8x32_binary(t, archsimd::Int8x32::max, max_slice<int8>)
        test_uint16x16_binary(t, archsimd::Uint16x16::max, max_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::max, max_slice<uint32>)
        test_uint8x32_binary(t, archsimd::Uint8x32::max, max_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int64x2_binary(t, archsimd::Int64x2::max, max_slice<int64>)
        test_int64x4_binary(t, archsimd::Int64x4::max, max_slice<int64>)
        test_uint64x2_binary(t, archsimd::Uint64x2::max, max_slice<uint64>)
        test_uint64x4_binary(t, archsimd::Uint64x4::max, max_slice<uint64>)
        test_int8x64_binary(t, archsimd::Int8x64::max, max_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::max, max_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::max, max_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::max, max_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::max, max_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::max, max_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::max, max_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::max, max_slice<uint64>)
    }
}

export function test_min_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::min, min_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::min, min_slice<int32>)
        test_int8x32_binary(t, archsimd::Int8x32::min, min_slice<int8>)
        test_uint16x16_binary(t, archsimd::Uint16x16::min, min_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::min, min_slice<uint32>)
        test_uint8x32_binary(t, archsimd::Uint8x32::min, min_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int64x2_binary(t, archsimd::Int64x2::min, min_slice<int64>)
        test_int64x4_binary(t, archsimd::Int64x4::min, min_slice<int64>)
        test_uint64x2_binary(t, archsimd::Uint64x2::min, min_slice<uint64>)
        test_uint64x4_binary(t, archsimd::Uint64x4::min, min_slice<uint64>)
        test_int8x64_binary(t, archsimd::Int8x64::min, min_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::min, min_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::min, min_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::min, min_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::min, min_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::min, min_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::min, min_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::min, min_slice<uint64>)
    }
}

export function test_and_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::and, and_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::and, and_slice<int32>)
        test_int64x4_binary(t, archsimd::Int64x4::and, and_slice<int64>)
        test_int8x32_binary(t, archsimd::Int8x32::and, and_slice<int8>)
        test_uint16x16_binary(t, archsimd::Uint16x16::and, and_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::and, and_slice<uint32>)
        test_uint64x4_binary(t, archsimd::Uint64x4::and, and_slice<uint64>)
        test_uint8x32_binary(t, archsimd::Uint8x32::and, and_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int8x64_binary(t, archsimd::Int8x64::and, and_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::and, and_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::and, and_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::and, and_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::and, and_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::and, and_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::and, and_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::and, and_slice<uint64>)
    }
}

export function test_and_not_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::and_not, and_not_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::and_not, and_not_slice<int32>)
        test_int64x4_binary(t, archsimd::Int64x4::and_not, and_not_slice<int64>)
        test_int8x32_binary(t, archsimd::Int8x32::and_not, and_not_slice<int8>)
        test_uint16x16_binary(t, archsimd::Uint16x16::and_not, and_not_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::and_not, and_not_slice<uint32>)
        test_uint64x4_binary(t, archsimd::Uint64x4::and_not, and_not_slice<uint64>)
        test_uint8x32_binary(t, archsimd::Uint8x32::and_not, and_not_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int8x64_binary(t, archsimd::Int8x64::and_not, and_not_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::and_not, and_not_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::and_not, and_not_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::and_not, and_not_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::and_not, and_not_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::and_not, and_not_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::and_not, and_not_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::and_not, and_not_slice<uint64>)
    }
}

export function test_xor_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::xor, xor_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::xor, xor_slice<int32>)
        test_int64x4_binary(t, archsimd::Int64x4::xor, xor_slice<int64>)
        test_int8x32_binary(t, archsimd::Int8x32::xor, xor_slice<int8>)
        test_uint16x16_binary(t, archsimd::Uint16x16::xor, xor_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::xor, xor_slice<uint32>)
        test_uint64x4_binary(t, archsimd::Uint64x4::xor, xor_slice<uint64>)
        test_uint8x32_binary(t, archsimd::Uint8x32::xor, xor_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int8x64_binary(t, archsimd::Int8x64::xor, xor_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::xor, xor_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::xor, xor_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::xor, xor_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::xor, xor_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::xor, xor_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::xor, xor_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::xor, xor_slice<uint64>)
    }
}

export function test_or_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::or, or_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::or, or_slice<int32>)
        test_int64x4_binary(t, archsimd::Int64x4::or, or_slice<int64>)
        test_int8x32_binary(t, archsimd::Int8x32::or, or_slice<int8>)
        test_uint16x16_binary(t, archsimd::Uint16x16::or, or_slice<uint16>)
        test_uint32x8_binary(t, archsimd::Uint32x8::or, or_slice<uint32>)
        test_uint64x4_binary(t, archsimd::Uint64x4::or, or_slice<uint64>)
        test_uint8x32_binary(t, archsimd::Uint8x32::or, or_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int8x64_binary(t, archsimd::Int8x64::or, or_slice<int8>)
        test_int16x32_binary(t, archsimd::Int16x32::or, or_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::or, or_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::or, or_slice<int64>)
        test_uint8x64_binary(t, archsimd::Uint8x64::or, or_slice<uint8>)
        test_uint16x32_binary(t, archsimd::Uint16x32::or, or_slice<uint16>)
        test_uint32x16_binary(t, archsimd::Uint32x16::or, or_slice<uint32>)
        test_uint64x8_binary(t, archsimd::Uint64x8::or, or_slice<uint64>)
    }
}

export function test_mul_amd64(t: &testing::T) {
    test_float32x8_binary(t, archsimd::Float32x8::mul, mul_slice<float32>)
    test_float64x4_binary(t, archsimd::Float64x4::mul, mul_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::mul, mul_slice<int16>)
        test_int32x8_binary(t, archsimd::Int32x8::mul, mul_slice<int32>)
        test_int8x32_binary(t, archsimd::Int8x32::mul, mul_slice<int8>)
        test_uint8x32_binary(t, archsimd::Uint8x32::mul, mul_slice<uint8>)
    }
    if archsimd::x86.avx512() {
        test_int64x2_binary(t, archsimd::Int64x2::mul, mul_slice<int64>)
        test_int64x4_binary(t, archsimd::Int64x4::mul, mul_slice<int64>)
        test_float32x16_binary(t, archsimd::Float32x16::mul, mul_slice<float32>)
        test_float64x8_binary(t, archsimd::Float64x8::mul, mul_slice<float>)
        test_int16x32_binary(t, archsimd::Int16x32::mul, mul_slice<int16>)
        test_int32x16_binary(t, archsimd::Int32x16::mul, mul_slice<int32>)
        test_int64x8_binary(t, archsimd::Int64x8::mul, mul_slice<int64>)
    }
}

export function test_div_amd64(t: &testing::T) {
    test_float32x8_binary(t, archsimd::Float32x8::div, div_slice<float32>)
    test_float64x4_binary(t, archsimd::Float64x4::div, div_slice<float>)
    if archsimd::x86.avx512() {
        test_float32x16_binary(t, archsimd::Float32x16::div, div_slice<float32>)
        test_float64x8_binary(t, archsimd::Float64x8::div, div_slice<float>)
    }
}

export function test_interleave_lo(t: &testing::T) {
    test_int16x8_binary(t, archsimd::Int16x8::interleave_lo, interleave_slice<int16>(128, false))
    test_int32x4_binary(t, archsimd::Int32x4::interleave_lo, interleave_slice<int32>(128, false))
    test_int64x2_binary(t, archsimd::Int64x2::interleave_lo, interleave_slice<int64>(128, false))
    test_uint16x8_binary(t, archsimd::Uint16x8::interleave_lo, interleave_slice<uint16>(128, false))
    test_uint32x4_binary(t, archsimd::Uint32x4::interleave_lo, interleave_slice<uint32>(128, false))
    test_uint64x2_binary(t, archsimd::Uint64x2::interleave_lo, interleave_slice<uint64>(128, false))
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::interleave_lo_grouped, interleave_slice<int16>(128, false))
        test_int32x8_binary(t, archsimd::Int32x8::interleave_lo_grouped, interleave_slice<int32>(128, false))
        test_int64x4_binary(t, archsimd::Int64x4::interleave_lo_grouped, interleave_slice<int64>(128, false))
        test_uint16x16_binary(t, archsimd::Uint16x16::interleave_lo_grouped, interleave_slice<uint16>(128, false))
        test_uint32x8_binary(t, archsimd::Uint32x8::interleave_lo_grouped, interleave_slice<uint32>(128, false))
        test_uint64x4_binary(t, archsimd::Uint64x4::interleave_lo_grouped, interleave_slice<uint64>(128, false))
    }
    if archsimd::x86.avx512() {
        test_int16x32_binary(t, archsimd::Int16x32::interleave_lo_grouped, interleave_slice<int16>(128, false))
        test_int32x16_binary(t, archsimd::Int32x16::interleave_lo_grouped, interleave_slice<int32>(128, false))
        test_int64x8_binary(t, archsimd::Int64x8::interleave_lo_grouped, interleave_slice<int64>(128, false))
        test_uint16x32_binary(t, archsimd::Uint16x32::interleave_lo_grouped, interleave_slice<uint16>(128, false))
        test_uint32x16_binary(t, archsimd::Uint32x16::interleave_lo_grouped, interleave_slice<uint32>(128, false))
        test_uint64x8_binary(t, archsimd::Uint64x8::interleave_lo_grouped, interleave_slice<uint64>(128, false))
    }
}

export function test_interleave_hi(t: &testing::T) {
    test_int16x8_binary(t, archsimd::Int16x8::interleave_hi, interleave_slice<int16>(128, true))
    test_int32x4_binary(t, archsimd::Int32x4::interleave_hi, interleave_slice<int32>(128, true))
    test_int64x2_binary(t, archsimd::Int64x2::interleave_hi, interleave_slice<int64>(128, true))
    test_uint16x8_binary(t, archsimd::Uint16x8::interleave_hi, interleave_slice<uint16>(128, true))
    test_uint32x4_binary(t, archsimd::Uint32x4::interleave_hi, interleave_slice<uint32>(128, true))
    test_uint64x2_binary(t, archsimd::Uint64x2::interleave_hi, interleave_slice<uint64>(128, true))
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::Int16x16::interleave_hi_grouped, interleave_slice<int16>(128, true))
        test_int32x8_binary(t, archsimd::Int32x8::interleave_hi_grouped, interleave_slice<int32>(128, true))
        test_int64x4_binary(t, archsimd::Int64x4::interleave_hi_grouped, interleave_slice<int64>(128, true))
        test_uint16x16_binary(t, archsimd::Uint16x16::interleave_hi_grouped, interleave_slice<uint16>(128, true))
        test_uint32x8_binary(t, archsimd::Uint32x8::interleave_hi_grouped, interleave_slice<uint32>(128, true))
        test_uint64x4_binary(t, archsimd::Uint64x4::interleave_hi_grouped, interleave_slice<uint64>(128, true))
    }
    if archsimd::x86.avx512() {
        test_int16x32_binary(t, archsimd::Int16x32::interleave_hi_grouped, interleave_slice<int16>(128, true))
        test_int32x16_binary(t, archsimd::Int32x16::interleave_hi_grouped, interleave_slice<int32>(128, true))
        test_int64x8_binary(t, archsimd::Int64x8::interleave_hi_grouped, interleave_slice<int64>(128, true))
        test_uint16x32_binary(t, archsimd::Uint16x32::interleave_hi_grouped, interleave_slice<uint16>(128, true))
        test_uint32x16_binary(t, archsimd::Uint32x16::interleave_hi_grouped, interleave_slice<uint32>(128, true))
        test_uint64x8_binary(t, archsimd::Uint64x8::interleave_hi_grouped, interleave_slice<uint64>(128, true))
    }
}
