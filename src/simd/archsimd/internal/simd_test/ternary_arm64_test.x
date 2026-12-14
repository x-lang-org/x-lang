// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/ternary_arm64_test.go
module simd_test

import simd.archsimd
import testing

export function test_mul_add(t: &testing::T) {
    test_float32x4_ternary_flaky(t, archsimd::Float32x4::mul_add, fma_slice<float32>, 0.001)
    test_float64x2_ternary_flaky(t, archsimd::Float64x2::mul_add, fma_slice<float>, 0.001)
    test_int8x16_ternary(t, archsimd::Int8x16::mul_add, ima_slice<int8>)
    test_int16x8_ternary(t, archsimd::Int16x8::mul_add, ima_slice<int16>)
    test_int32x4_ternary(t, archsimd::Int32x4::mul_add, ima_slice<int32>)
    test_uint8x16_ternary(t, archsimd::Uint8x16::mul_add, ima_slice<uint8>)
    test_uint16x8_ternary(t, archsimd::Uint16x8::mul_add, ima_slice<uint16>)
    test_uint32x4_ternary(t, archsimd::Uint32x4::mul_add, ima_slice<uint32>)
}
