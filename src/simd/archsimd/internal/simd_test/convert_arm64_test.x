// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/convert_arm64_test.go
module simd_test

import simd.archsimd
import testing

export function test_convert_arm64(t: &testing::T) {
    test_float64x2_convert_to_float32(t, archsimd::Float64x2::convert_to_float32, map1<float>(to_float32))
    test_float32x4_convert_lo_to_float64x2(t, archsimd::Float32x4::convert_lo2_to_float64, map1n<float32>(to_float64, 2))
    test_float32x4_convert_to_int32(t, archsimd::Float32x4::convert_to_int32, map1<float32>(float_to_int32_arm64))
    test_float64x2_convert_to_int64(t, archsimd::Float64x2::convert_to_int64, map1<float>(float_to_int64_arm64))
    test_float32x4_convert_to_uint32(t, archsimd::Float32x4::convert_to_uint32, map1<float32>(float_to_uint32_arm64))
    test_float64x2_convert_to_uint64(t, archsimd::Float64x2::convert_to_uint64, map1<float>(float_to_uint64_arm64))
    test_int32x4_convert_to_float32(t, archsimd::Int32x4::convert_to_float32, map1<int32>(to_float32))
    test_int64x2_convert_to_float64(t, archsimd::Int64x2::convert_to_float64, map1<int64>(to_float64))
    test_uint32x4_convert_to_float32(t, archsimd::Uint32x4::convert_to_float32, map1<uint32>(to_float32))
    test_uint64x2_convert_to_float64(t, archsimd::Uint64x2::convert_to_float64, map1<uint64>(to_float64))
}

export function test_truncate_arm64(t: &testing::T) {
    test_int16x8_convert_to_int8(t, archsimd::Int16x8::trunc_to_int8, map1<int16>(to_int8))
    test_int32x4_convert_to_int16(t, archsimd::Int32x4::trunc_to_int16, map1<int32>(to_int16))
    test_int64x2_convert_to_int32(t, archsimd::Int64x2::trunc_to_int32, map1<int64>(to_int32))
    test_uint16x8_convert_to_uint8(t, archsimd::Uint16x8::trunc_to_uint8, map1<uint16>(to_uint8))
    test_uint32x4_convert_to_uint16(t, archsimd::Uint32x4::trunc_to_uint16, map1<uint32>(to_uint16))
    test_uint64x2_convert_to_uint32(t, archsimd::Uint64x2::trunc_to_uint32, map1<uint64>(to_uint32))
}
