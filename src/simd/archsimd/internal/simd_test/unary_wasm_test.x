// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && wasm

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/unary_wasm_test.go
module simd_test

import simd.archsimd
import testing

export function test_ones_count_wasm(t: &testing::T) {
    test_int16x8_unary(t, archsimd::Int16x8::ones_count, map1<int16>(ones_count))
    test_uint16x8_unary(t, archsimd::Uint16x8::ones_count, map1<uint16>(ones_count))
    test_int32x4_unary(t, archsimd::Int32x4::ones_count, map1<int32>(ones_count))
    test_uint32x4_unary(t, archsimd::Uint32x4::ones_count, map1<uint32>(ones_count))
    test_int64x2_unary(t, archsimd::Int64x2::ones_count, map1<int64>(ones_count))
    test_uint64x2_unary(t, archsimd::Uint64x2::ones_count, map1<uint64>(ones_count))
}
