// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/reduce_arm64_test.go
module simd_test

import simd.archsimd
import testing

export function test_reduce_sum(t: &testing::T) {
    test_int8x16_reduce(t, archsimd::Int8x16::reduce_sum, function(x: [int8]) -> int8 {
        return reduce_slice(x, add<int8>)
    })
    test_int16x8_reduce(t, archsimd::Int16x8::reduce_sum, function(x: [int16]) -> int16 {
        return reduce_slice(x, add<int16>)
    })
    test_int32x4_reduce(t, archsimd::Int32x4::reduce_sum, function(x: [int32]) -> int32 {
        return reduce_slice(x, add<int32>)
    })
    test_uint8x16_reduce(t, archsimd::Uint8x16::reduce_sum, function(x: [uint8]) -> uint8 {
        return reduce_slice(x, add<uint8>)
    })
    test_uint16x8_reduce(t, archsimd::Uint16x8::reduce_sum, function(x: [uint16]) -> uint16 {
        return reduce_slice(x, add<uint16>)
    })
    test_uint32x4_reduce(t, archsimd::Uint32x4::reduce_sum, function(x: [uint32]) -> uint32 {
        return reduce_slice(x, add<uint32>)
    })
}

export function test_reduce_max(t: &testing::T) {
    test_int8x16_reduce(t, archsimd::Int8x16::reduce_max, function(x: [int8]) -> int8 {
        return reduce_slice(x, max_<int8>)
    })
    test_int16x8_reduce(t, archsimd::Int16x8::reduce_max, function(x: [int16]) -> int16 {
        return reduce_slice(x, max_<int16>)
    })
    test_int32x4_reduce(t, archsimd::Int32x4::reduce_max, function(x: [int32]) -> int32 {
        return reduce_slice(x, max_<int32>)
    })
    test_uint8x16_reduce(t, archsimd::Uint8x16::reduce_max, function(x: [uint8]) -> uint8 {
        return reduce_slice(x, max_<uint8>)
    })
    test_uint16x8_reduce(t, archsimd::Uint16x8::reduce_max, function(x: [uint16]) -> uint16 {
        return reduce_slice(x, max_<uint16>)
    })
    test_uint32x4_reduce(t, archsimd::Uint32x4::reduce_max, function(x: [uint32]) -> uint32 {
        return reduce_slice(x, max_<uint32>)
    })
    test_float32x4_reduce(t, archsimd::Float32x4::reduce_max, function(x: [float32]) -> float32 {
        return reduce_slice(x, max_<float32>)
    })
}

export function test_reduce_min(t: &testing::T) {
    test_int8x16_reduce(t, archsimd::Int8x16::reduce_min, function(x: [int8]) -> int8 {
        return reduce_slice(x, min_<int8>)
    })
    test_int16x8_reduce(t, archsimd::Int16x8::reduce_min, function(x: [int16]) -> int16 {
        return reduce_slice(x, min_<int16>)
    })
    test_int32x4_reduce(t, archsimd::Int32x4::reduce_min, function(x: [int32]) -> int32 {
        return reduce_slice(x, min_<int32>)
    })
    test_uint8x16_reduce(t, archsimd::Uint8x16::reduce_min, function(x: [uint8]) -> uint8 {
        return reduce_slice(x, min_<uint8>)
    })
    test_uint16x8_reduce(t, archsimd::Uint16x8::reduce_min, function(x: [uint16]) -> uint16 {
        return reduce_slice(x, min_<uint16>)
    })
    test_uint32x4_reduce(t, archsimd::Uint32x4::reduce_min, function(x: [uint32]) -> uint32 {
        return reduce_slice(x, min_<uint32>)
    })
    test_float32x4_reduce(t, archsimd::Float32x4::reduce_min, function(x: [float32]) -> float32 {
        return reduce_slice(x, min_<float32>)
    })
}
