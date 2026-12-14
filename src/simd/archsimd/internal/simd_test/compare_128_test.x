// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/compare_128_test.go
module simd_test

import simd.archsimd
import testing

export function test_less(t: &testing::T) {
    test_float32x4_compare(t, archsimd::float32x4.less, less_slice<float32>)
    test_float64x2_compare(t, archsimd::float64x2.less, less_slice<float>)
    test_int16x8_compare(t, archsimd::int16x8.less, less_slice<int16>)
    test_int32x4_compare(t, archsimd::int32x4.less, less_slice<int32>)
    test_int64x2_compare(t, archsimd::int64x2.less, less_slice<int64>)
    test_int8x16_compare(t, archsimd::int8x16.less, less_slice<int8>)
    test_uint16x8_compare(t, archsimd::uint16x8.less, less_slice<uint16>)
    test_uint32x4_compare(t, archsimd::uint32x4.less, less_slice<uint32>)
    test_uint64x2_compare(t, archsimd::uint64x2.less, less_slice<uint64>)
    test_uint8x16_compare(t, archsimd::uint8x16.less, less_slice<uint8>)
}

export function test_less_equal(t: &testing::T) {
    test_float32x4_compare(t, archsimd::float32x4.less_equal, less_equal_slice<float32>)
    test_float64x2_compare(t, archsimd::float64x2.less_equal, less_equal_slice<float>)
    test_int16x8_compare(t, archsimd::int16x8.less_equal, less_equal_slice<int16>)
    test_int32x4_compare(t, archsimd::int32x4.less_equal, less_equal_slice<int32>)
    test_int64x2_compare(t, archsimd::int64x2.less_equal, less_equal_slice<int64>)
    test_int8x16_compare(t, archsimd::int8x16.less_equal, less_equal_slice<int8>)
    test_uint16x8_compare(t, archsimd::uint16x8.less_equal, less_equal_slice<uint16>)
    test_uint32x4_compare(t, archsimd::uint32x4.less_equal, less_equal_slice<uint32>)
    test_uint64x2_compare(t, archsimd::uint64x2.less_equal, less_equal_slice<uint64>)
    test_uint8x16_compare(t, archsimd::uint8x16.less_equal, less_equal_slice<uint8>)
}

export function test_greater(t: &testing::T) {
    test_float32x4_compare(t, archsimd::float32x4.greater, greater_slice<float32>)
    test_float64x2_compare(t, archsimd::float64x2.greater, greater_slice<float>)
    test_int16x8_compare(t, archsimd::int16x8.greater, greater_slice<int16>)
    test_int32x4_compare(t, archsimd::int32x4.greater, greater_slice<int32>)
    test_int64x2_compare(t, archsimd::int64x2.greater, greater_slice<int64>)
    test_int8x16_compare(t, archsimd::int8x16.greater, greater_slice<int8>)
    test_uint16x8_compare(t, archsimd::uint16x8.greater, greater_slice<uint16>)
    test_uint32x4_compare(t, archsimd::uint32x4.greater, greater_slice<uint32>)
    test_uint64x2_compare(t, archsimd::uint64x2.greater, greater_slice<uint64>)
    test_uint8x16_compare(t, archsimd::uint8x16.greater, greater_slice<uint8>)
}

export function test_greater_equal(t: &testing::T) {
    test_float32x4_compare(t, archsimd::float32x4.greater_equal, greater_equal_slice<float32>)
    test_float64x2_compare(t, archsimd::float64x2.greater_equal, greater_equal_slice<float>)
    test_int16x8_compare(t, archsimd::int16x8.greater_equal, greater_equal_slice<int16>)
    test_int32x4_compare(t, archsimd::int32x4.greater_equal, greater_equal_slice<int32>)
    test_int64x2_compare(t, archsimd::int64x2.greater_equal, greater_equal_slice<int64>)
    test_int8x16_compare(t, archsimd::int8x16.greater_equal, greater_equal_slice<int8>)
    test_uint16x8_compare(t, archsimd::uint16x8.greater_equal, greater_equal_slice<uint16>)
    test_uint32x4_compare(t, archsimd::uint32x4.greater_equal, greater_equal_slice<uint32>)
    test_uint64x2_compare(t, archsimd::uint64x2.greater_equal, greater_equal_slice<uint64>)
    test_uint8x16_compare(t, archsimd::uint8x16.greater_equal, greater_equal_slice<uint8>)
}

export function test_equal(t: &testing::T) {
    test_float32x4_compare(t, archsimd::float32x4.equal, equal_slice<float32>)
    test_float64x2_compare(t, archsimd::float64x2.equal, equal_slice<float>)
    test_int16x8_compare(t, archsimd::int16x8.equal, equal_slice<int16>)
    test_int32x4_compare(t, archsimd::int32x4.equal, equal_slice<int32>)
    test_int64x2_compare(t, archsimd::int64x2.equal, equal_slice<int64>)
    test_int8x16_compare(t, archsimd::int8x16.equal, equal_slice<int8>)
    test_uint16x8_compare(t, archsimd::uint16x8.equal, equal_slice<uint16>)
    test_uint32x4_compare(t, archsimd::uint32x4.equal, equal_slice<uint32>)
    test_uint64x2_compare(t, archsimd::uint64x2.equal, equal_slice<uint64>)
    test_uint8x16_compare(t, archsimd::uint8x16.equal, equal_slice<uint8>)
}

export function test_not_equal(t: &testing::T) {
    test_float32x4_compare(t, archsimd::float32x4.not_equal, not_equal_slice<float32>)
    test_float64x2_compare(t, archsimd::float64x2.not_equal, not_equal_slice<float>)
    test_int16x8_compare(t, archsimd::int16x8.not_equal, not_equal_slice<int16>)
    test_int32x4_compare(t, archsimd::int32x4.not_equal, not_equal_slice<int32>)
    test_int64x2_compare(t, archsimd::int64x2.not_equal, not_equal_slice<int64>)
    test_int8x16_compare(t, archsimd::int8x16.not_equal, not_equal_slice<int8>)
    test_uint16x8_compare(t, archsimd::uint16x8.not_equal, not_equal_slice<uint16>)
    test_uint32x4_compare(t, archsimd::uint32x4.not_equal, not_equal_slice<uint32>)
    test_uint64x2_compare(t, archsimd::uint64x2.not_equal, not_equal_slice<uint64>)
    test_uint8x16_compare(t, archsimd::uint8x16.not_equal, not_equal_slice<uint8>)
}

export function test_masked(mutable t: &testing::T) {
    for_slice_pair(t, int8s, 16, function(x: [int8], y: [int8]) -> boolean {
        t.common.helper()
        let a = archsimd::load_int8x16(x)
        let mask = archsimd::load_int8x16(y).greater(archsimd::Int8x16 {})
        let g = ([int8])::with_length(16)
        a.masked(mask).store(g)
        let mutable w = ([int8])::with_length(16)
        for i in 0..<w.length() {
            if y[i] > 0 {
                w[i] = x[i]
            }
        }
        return check_slices_log_input(t, g, w, 0.0, function() {
            t.common.helper()
            t.common.logf("x=%v, y=%v", x, y)
        })
    })
    for_slice_pair(t, float64s, 2, function(x: [float], y: [float]) -> boolean {
        t.common.helper()
        let a = archsimd::load_float64x2(x)
        let mask = archsimd::load_float64x2(y).greater(archsimd::Float64x2 {})
        let g = ([float])::with_length(2)
        a.masked(mask).store(g)
        let mutable w = ([float])::with_length(2)
        for i in 0..<w.length() {
            if y[i] > 0 {
                w[i] = x[i]
            }
        }
        return check_slices_log_input(t, g, w, 0.0, function() {
            t.common.helper()
            t.common.logf("x=%v, y=%v", x, y)
        })
    })
}

export function test_if_else(mutable t: &testing::T) {
    for_slice_triple(t, int8s, 16, function(x: [int8], y: [int8], m: [int8]) -> boolean {
        t.common.helper()
        let a = archsimd::load_int8x16(x)
        let b = archsimd::load_int8x16(y)
        let mask = archsimd::load_int8x16(m).greater(archsimd::Int8x16 {})
        let g = ([int8])::with_length(16)
        a.if_else(mask, b).store(g)
        let mutable w = ([int8])::with_length(16)
        for i in 0..<w.length() {
            if m[i] > 0 {
                w[i] = x[i]
            } else {
                w[i] = y[i]
            }
        }
        return check_slices_log_input(t, g, w, 0.0, function() {
            t.common.helper()
            t.common.logf("x=%v, y=%v, m=%v", x, y, m)
        })
    })
    for_slice_triple(t, float32s, 4, function(x: [float32], y: [float32], m: [float32]) -> boolean {
        t.common.helper()
        let a = archsimd::load_float32x4(x)
        let b = archsimd::load_float32x4(y)
        let mask = archsimd::load_float32x4(m).greater(archsimd::Float32x4 {})
        let g = ([float32])::with_length(4)
        a.if_else(mask, b).store(g)
        let mutable w = ([float32])::with_length(4)
        for i in 0..<w.length() {
            if m[i] > 0 {
                w[i] = x[i]
            } else {
                w[i] = y[i]
            }
        }
        return check_slices_log_input(t, g, w, 0.0, function() {
            t.common.helper()
            t.common.logf("x=%v, y=%v, m=%v", x, y, m)
        })
    })
}
