// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/binary_arm64_test.go
module simd_test

import simd.archsimd
import testing

export function test_concat_even(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::concat_even, deinterleave_slice<int8>(128, false))
    test_int16x8_binary(t, archsimd::Int16x8::concat_even, deinterleave_slice<int16>(128, false))
    test_int32x4_binary(t, archsimd::Int32x4::concat_even, deinterleave_slice<int32>(128, false))
    test_int64x2_binary(t, archsimd::Int64x2::concat_even, deinterleave_slice<int64>(128, false))
    test_uint8x16_binary(t, archsimd::Uint8x16::concat_even, deinterleave_slice<uint8>(128, false))
    test_uint16x8_binary(t, archsimd::Uint16x8::concat_even, deinterleave_slice<uint16>(128, false))
    test_uint32x4_binary(t, archsimd::Uint32x4::concat_even, deinterleave_slice<uint32>(128, false))
    test_uint64x2_binary(t, archsimd::Uint64x2::concat_even, deinterleave_slice<uint64>(128, false))
}

export function test_concat_odd(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::concat_odd, deinterleave_slice<int8>(128, true))
    test_int16x8_binary(t, archsimd::Int16x8::concat_odd, deinterleave_slice<int16>(128, true))
    test_int32x4_binary(t, archsimd::Int32x4::concat_odd, deinterleave_slice<int32>(128, true))
    test_int64x2_binary(t, archsimd::Int64x2::concat_odd, deinterleave_slice<int64>(128, true))
    test_uint8x16_binary(t, archsimd::Uint8x16::concat_odd, deinterleave_slice<uint8>(128, true))
    test_uint16x8_binary(t, archsimd::Uint16x8::concat_odd, deinterleave_slice<uint16>(128, true))
    test_uint32x4_binary(t, archsimd::Uint32x4::concat_odd, deinterleave_slice<uint32>(128, true))
    test_uint64x2_binary(t, archsimd::Uint64x2::concat_odd, deinterleave_slice<uint64>(128, true))
}

export function test_interleave_even(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::interleave_even, transpose_slice<int8>(128, false))
    test_int16x8_binary(t, archsimd::Int16x8::interleave_even, transpose_slice<int16>(128, false))
    test_int32x4_binary(t, archsimd::Int32x4::interleave_even, transpose_slice<int32>(128, false))
    test_int64x2_binary(t, archsimd::Int64x2::interleave_even, transpose_slice<int64>(128, false))
    test_uint8x16_binary(t, archsimd::Uint8x16::interleave_even, transpose_slice<uint8>(128, false))
    test_uint16x8_binary(t, archsimd::Uint16x8::interleave_even, transpose_slice<uint16>(128, false))
    test_uint32x4_binary(t, archsimd::Uint32x4::interleave_even, transpose_slice<uint32>(128, false))
    test_uint64x2_binary(t, archsimd::Uint64x2::interleave_even, transpose_slice<uint64>(128, false))
}

export function test_interleave_odd(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::interleave_odd, transpose_slice<int8>(128, true))
    test_int16x8_binary(t, archsimd::Int16x8::interleave_odd, transpose_slice<int16>(128, true))
    test_int32x4_binary(t, archsimd::Int32x4::interleave_odd, transpose_slice<int32>(128, true))
    test_int64x2_binary(t, archsimd::Int64x2::interleave_odd, transpose_slice<int64>(128, true))
    test_uint8x16_binary(t, archsimd::Uint8x16::interleave_odd, transpose_slice<uint8>(128, true))
    test_uint16x8_binary(t, archsimd::Uint16x8::interleave_odd, transpose_slice<uint16>(128, true))
    test_uint32x4_binary(t, archsimd::Uint32x4::interleave_odd, transpose_slice<uint32>(128, true))
    test_uint64x2_binary(t, archsimd::Uint64x2::interleave_odd, transpose_slice<uint64>(128, true))
}

export function test_interleave_lo_arm64(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::interleave_lo, interleave_slice<int8>(128, false))
    test_int16x8_binary(t, archsimd::Int16x8::interleave_lo, interleave_slice<int16>(128, false))
    test_int32x4_binary(t, archsimd::Int32x4::interleave_lo, interleave_slice<int32>(128, false))
    test_int64x2_binary(t, archsimd::Int64x2::interleave_lo, interleave_slice<int64>(128, false))
    test_uint8x16_binary(t, archsimd::Uint8x16::interleave_lo, interleave_slice<uint8>(128, false))
    test_uint16x8_binary(t, archsimd::Uint16x8::interleave_lo, interleave_slice<uint16>(128, false))
    test_uint32x4_binary(t, archsimd::Uint32x4::interleave_lo, interleave_slice<uint32>(128, false))
    test_uint64x2_binary(t, archsimd::Uint64x2::interleave_lo, interleave_slice<uint64>(128, false))
}

export function test_interleave_hi_arm64(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::interleave_hi, interleave_slice<int8>(128, true))
    test_int16x8_binary(t, archsimd::Int16x8::interleave_hi, interleave_slice<int16>(128, true))
    test_int32x4_binary(t, archsimd::Int32x4::interleave_hi, interleave_slice<int32>(128, true))
    test_int64x2_binary(t, archsimd::Int64x2::interleave_hi, interleave_slice<int64>(128, true))
    test_uint8x16_binary(t, archsimd::Uint8x16::interleave_hi, interleave_slice<uint8>(128, true))
    test_uint16x8_binary(t, archsimd::Uint16x8::interleave_hi, interleave_slice<uint16>(128, true))
    test_uint32x4_binary(t, archsimd::Uint32x4::interleave_hi, interleave_slice<uint32>(128, true))
    test_uint64x2_binary(t, archsimd::Uint64x2::interleave_hi, interleave_slice<uint64>(128, true))
}

export function test_or_not(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::or_not, or_not_slice<int8>)
    test_int16x8_binary(t, archsimd::Int16x8::or_not, or_not_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::or_not, or_not_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::or_not, or_not_slice<int64>)
    test_uint8x16_binary(t, archsimd::Uint8x16::or_not, or_not_slice<uint8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::or_not, or_not_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::or_not, or_not_slice<uint32>)
    test_uint64x2_binary(t, archsimd::Uint64x2::or_not, or_not_slice<uint64>)
}
