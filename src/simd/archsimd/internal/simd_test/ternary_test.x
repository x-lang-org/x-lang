// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/ternary_test.go
module simd_test

import simd.archsimd
import testing

export function test_fma(t: &testing::T) {
    if archsimd::x86.avx512() {
        test_float32x4_ternary_flaky(t, archsimd::Float32x4::mul_add, fma_slice<float32>, 0.001)
        test_float32x8_ternary_flaky(t, archsimd::Float32x8::mul_add, fma_slice<float32>, 0.001)
        test_float32x16_ternary_flaky(t, archsimd::Float32x16::mul_add, fma_slice<float32>, 0.001)
        test_float64x2_ternary(t, archsimd::Float64x2::mul_add, fma_slice<float>)
        test_float64x4_ternary(t, archsimd::Float64x4::mul_add, fma_slice<float>)
        test_float64x8_ternary(t, archsimd::Float64x8::mul_add, fma_slice<float>)
    }
}
