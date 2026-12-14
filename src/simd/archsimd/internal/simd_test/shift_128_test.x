// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/shift_128_test.go
module simd_test

import runtime
import simd.archsimd
import testing

export function test_rotate_all_left(mutable t: &testing::T) {
    let x = 0x81 as uint8
    {
        let y = rotl(x, 1)
        if y != 3 {
            t.common.errorf("Expected 3, got 0x%x", y)
        }
    }
    {
        let y = rotl(x, 7)
        if y != 0xc0 {
            t.common.errorf("Expected 0xc0, got 0x%x", y)
        }
    }
    {
        let y = rotr(x, 4)
        if y != 0x18 {
            t.common.errorf("Expected 0x18, got 0x%x", y)
        }
    }
    {
        let mutable i = 0 as uint64
        while i < 65 {
            test_uint64x2_unary(t, curry2(archsimd::uint64x2.rotate_all_left, i), rotl_of_slice<uint64>(i))
            test_uint32x4_unary(t, curry2(archsimd::uint32x4.rotate_all_left, i), rotl_of_slice<uint32>(i))
            i += 1
        }
    }
}

export function test_rotate_all_right(mutable t: &testing::T) {
    let x = 0x81 as uint8
    {
        let y = rotr(x, 1)
        if y != 0xc0 {
            t.common.errorf("Expected 0xc0, got 0x%x", y)
        }
    }
    {
        let y = rotr(x, 7)
        if y != 3 {
            t.common.errorf("Expected 3, got 0x%x", y)
        }
    }
    {
        let y = rotr(x, 4)
        if y != 0x18 {
            t.common.errorf("Expected 0x18, got 0x%x", y)
        }
    }
    {
        let mutable i = 0 as uint64
        while i < 65 {
            test_uint64x2_unary(t, curry2(archsimd::uint64x2.rotate_all_right, i), rotr_of_slice<uint64>(i))
            test_uint32x4_unary(t, curry2(archsimd::uint32x4.rotate_all_right, i), rotr_of_slice<uint32>(i))
            i += 1
        }
    }
}

export function test_shift_all(t: &testing::T) {
    let hide = hide_const<uint64>
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left(2)
    }, map1(function(x: int32) -> int32 {
        return x << 2
    }))
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left(hide(2))
    }, map1(function(x: int32) -> int32 {
        return x << hide(2)
    }))
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left(0x1000)
    }, map1(function(x: int32) -> int32 {
        return x << hide(0x1000)
    }))
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left(hide(0x1000))
    }, map1(function(x: int32) -> int32 {
        return x << hide(0x1000)
    }))
    test_int16x8_shift_all(t, archsimd::int16x8.shift_all_left, shift_all_left_slice<int16>)
    test_int32x4_shift_all(t, archsimd::int32x4.shift_all_left, shift_all_left_slice<int32>)
    test_int64x2_shift_all(t, archsimd::int64x2.shift_all_left, shift_all_left_slice<int64>)
    test_uint16x8_shift_all(t, archsimd::uint16x8.shift_all_left, shift_all_left_slice<uint16>)
    test_uint32x4_shift_all(t, archsimd::uint32x4.shift_all_left, shift_all_left_slice<uint32>)
    test_uint64x2_shift_all(t, archsimd::uint64x2.shift_all_left, shift_all_left_slice<uint64>)
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right(2)
    }, map1(function(x: int32) -> int32 {
        return x >> 2
    }))
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right(hide(2))
    }, map1(function(x: int32) -> int32 {
        return x >> hide(2)
    }))
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right(0x1000)
    }, map1(function(x: int32) -> int32 {
        return x >> hide(0x1000)
    }))
    test_int32x4_unary(t, function(x: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right(hide(0x1000))
    }, map1(function(x: int32) -> int32 {
        return x >> hide(0x1000)
    }))
    test_int16x8_shift_all(t, archsimd::int16x8.shift_all_right, shift_all_right_slice<int16>)
    test_int32x4_shift_all(t, archsimd::int32x4.shift_all_right, shift_all_right_slice<int32>)
    if runtime::GOARCH != "amd64" or archsimd::x86.avx512() {
        test_int64x2_shift_all(t, archsimd::int64x2.shift_all_right, shift_all_right_slice<int64>)
    }
    test_uint32x4_unary(t, function(x: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right(2)
    }, map1(function(x: uint32) -> uint32 {
        return x >> 2
    }))
    test_uint32x4_unary(t, function(x: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right(hide(2))
    }, map1(function(x: uint32) -> uint32 {
        return x >> hide(2)
    }))
    test_uint32x4_unary(t, function(x: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right(0x1000)
    }, map1(function(x: uint32) -> uint32 {
        return x >> hide(0x1000)
    }))
    test_uint32x4_unary(t, function(x: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right(hide(0x1000))
    }, map1(function(x: uint32) -> uint32 {
        return x >> hide(0x1000)
    }))
    test_uint16x8_shift_all(t, archsimd::uint16x8.shift_all_right, shift_all_right_slice<uint16>)
    test_uint32x4_shift_all(t, archsimd::uint32x4.shift_all_right, shift_all_right_slice<uint32>)
    test_uint64x2_shift_all(t, archsimd::uint64x2.shift_all_right, shift_all_right_slice<uint64>)
}

let test_shift_all_amts: [uint64] = [0, 1, 3, 7, 15, 31, 63, 128, 1024]
