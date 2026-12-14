// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/shift_arm64_test.go
module simd_test

import simd.archsimd
import testing

export function test_shift(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::shift, shift_slice<int8>)
    test_int16x8_binary(t, archsimd::Int16x8::shift, shift_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::shift, shift_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::shift, shift_slice<int64>)
    test_uint8x16_shift(t, archsimd::Uint8x16::shift, shift_mixed_slice<uint8, int8>)
    test_uint16x8_shift(t, archsimd::Uint16x8::shift, shift_mixed_slice<uint16, int16>)
    test_uint32x4_shift(t, archsimd::Uint32x4::shift, shift_mixed_slice<uint32, int32>)
    test_uint64x2_shift(t, archsimd::Uint64x2::shift, shift_mixed_slice<uint64, int64>)
}

export function test_shift_saturated(t: &testing::T) {
    test_int8x16_binary(t, archsimd::Int8x16::shift_saturated, shift_saturating_signed_slice<int8>)
    test_int16x8_binary(t, archsimd::Int16x8::shift_saturated, shift_saturating_signed_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::shift_saturated, shift_saturating_signed_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::shift_saturated, shift_saturating_signed_slice<int64>)
    test_uint8x16_shift(t, archsimd::Uint8x16::shift_saturated, shift_saturating_unsigned_slice<uint8, int8>)
    test_uint16x8_shift(t, archsimd::Uint16x8::shift_saturated, shift_saturating_unsigned_slice<uint16, int16>)
    test_uint32x4_shift(t, archsimd::Uint32x4::shift_saturated, shift_saturating_unsigned_slice<uint32, int32>)
    test_uint64x2_shift(t, archsimd::Uint64x2::shift_saturated, shift_saturating_unsigned_slice<uint64, int64>)
}

export function test_concat_shift_bytes_right(mutable t: &testing::T) {
    let hide = hide_const<uint64>
    let csbr = function(shift: uint64) -> ([uint8], [uint8]) -> [uint8] {
        return function(x: [uint8], y: [uint8]) -> [uint8] {
            let mutable z = ([uint8])::with_length(x.length())
            for i in 0..<z.length() {
                let target = i + (shift as integer)
                if target < 16 {
                    z[i] = y[target]
                } else if target < 32 {
                    z[i] = x[target - 16]
                }
            }
            return z
        }
    }
    t.run("Uint8x16", function(mutable t: &testing::T) {
        for shift in [0, 2, 8, 15] {
            t.log("shift", shift)
            test_uint8x16_binary(t, function(x: archsimd::Uint8x16, y: archsimd::Uint8x16) -> archsimd::Uint8x16 {
                return x.concat_shift_bytes_right(y, shift)
            }, csbr(shift))
            test_uint8x16_binary(t, function(x: archsimd::Uint8x16, y: archsimd::Uint8x16) -> archsimd::Uint8x16 {
                return x.concat_shift_bytes_right(y, hide(shift))
            }, csbr(hide(shift)))
        }
    })
}

export function test_shift_all8(t: &testing::T) {
    test_int8x16_shift_all(t, archsimd::Int8x16::shift_all_left, shift_all_left_slice<int8>)
    test_uint8x16_shift_all(t, archsimd::Uint8x16::shift_all_left, shift_all_left_slice<uint8>)
    test_int8x16_shift_all(t, archsimd::Int8x16::shift_all_right, shift_all_right_slice<int8>)
    test_uint8x16_shift_all(t, archsimd::Uint8x16::shift_all_right, shift_all_right_slice<uint8>)
}
