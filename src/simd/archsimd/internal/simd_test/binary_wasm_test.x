// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && wasm

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/binary_wasm_test.go
module simd_test

import simd.archsimd
import testing

export function test_max_wasm(t: &testing::T) {
    test_int64x2_binary(t, archsimd::Int64x2::max, max_slice<int64>)
    test_uint64x2_binary(t, archsimd::Uint64x2::max, max_slice<uint64>)
}

export function test_min_wasm(t: &testing::T) {
    test_int64x2_binary(t, archsimd::Int64x2::min, min_slice<int64>)
    test_uint64x2_binary(t, archsimd::Uint64x2::min, min_slice<uint64>)
}

export function test_mul_wasm(t: &testing::T) {
    test_int64x2_binary(t, archsimd::Int64x2::mul, mul_slice<int64>)
    test_uint64x2_binary(t, archsimd::Uint64x2::mul, mul_slice<uint64>)
}
