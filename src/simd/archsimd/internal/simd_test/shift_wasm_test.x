// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.simd && wasm

// X 0.0.1 — src/simd/archsimd/internal/simd_test/shift_wasm_test.x
module simd_test

import simd.archsimd
import testing

export function test_shift_all8(t: &testing::T) {
    test_int8x16_shift_all(t, archsimd::Int8x16::shift_all_left, shift_all_left_slice<int8>)
    test_uint8x16_shift_all(t, archsimd::Uint8x16::shift_all_left, shift_all_left_slice<uint8>)
    test_int8x16_shift_all(t, archsimd::Int8x16::shift_all_right, shift_all_right_slice<int8>)
    test_uint8x16_shift_all(t, archsimd::Uint8x16::shift_all_right, shift_all_right_slice<uint8>)
}
