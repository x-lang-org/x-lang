// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/shift_amd64_test.go
module simd_test

import simd.archsimd
import testing

export function test_rotate_all_left_amd64(mutable t: &testing::T) {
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
            test_uint64x4_unary(t, curry2(archsimd::uint64x4.rotate_all_left, i), rotl_of_slice<uint64>(i))
            test_uint32x8_unary(t, curry2(archsimd::uint32x8.rotate_all_left, i), rotl_of_slice<uint32>(i))
            i += 1
        }
    }
}

export function test_rotate_all_right_amd64(mutable t: &testing::T) {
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
            test_uint64x4_unary(t, curry2(archsimd::uint64x4.rotate_all_right, i), rotr_of_slice<uint64>(i))
            test_uint32x8_unary(t, curry2(archsimd::uint32x8.rotate_all_right, i), rotr_of_slice<uint32>(i))
            i += 1
        }
    }
}

export function test_shift(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("requires AVX2")
    }
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_left(y.as_uint32x4())
    }, map2(function(x: int32, y: int32) -> int32 {
        return x << (y as uint32)
    }))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_right(y.as_uint32x4())
    }, map2(function(x: int32, y: int32) -> int32 {
        return x >> (y as uint32)
    }))
    test_uint32x4_binary(t, function(x: archsimd::Uint32x4, y: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_right(y)
    }, map2(function(x: uint32, y: uint32) -> uint32 {
        return x >> y
    }))
}

function concat_int32s(x: int32, y: int32) -> int64 {
    return ((x as int64) << 32) | (y as uint32 as int64)
}

function concat_uint32s(x: uint32, y: uint32) -> uint64 {
    return ((x as uint64) << 32) | (y as uint64)
}

export function test_shift_all_concat(mutable t: &testing::T) {
    if not archsimd::x86.avx512_vbmi2() {
        t.common.skip("requires AVX512-VBMI2")
    }
    let hide = hide_const<uint64>
    let salc = function(shift: uint64) -> (int32, int32) -> int32 {
        return function(x: int32, y: int32) -> int32 {
            return (concat_int32s(x, y) >> (32 - shift % 32)) as int32
        }
    }
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left_concat_mod32(y, 2)
    }, map2(salc(2)))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left_concat_mod32(y, hide(2))
    }, map2(salc(hide(2))))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left_concat_mod32(y, 128)
    }, map2(salc(128)))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_left_concat_mod32(y, hide(128))
    }, map2(salc(hide(128))))
    let sarc = function(shift: uint64) -> (int32, int32) -> int32 {
        return function(x: int32, y: int32) -> int32 {
            return (concat_int32s(y, x) >> (shift % 32)) as int32
        }
    }
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right_concat_mod32(y, 2)
    }, map2(sarc(2)))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right_concat_mod32(y, hide(2))
    }, map2(sarc(hide(2))))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right_concat_mod32(y, 128)
    }, map2(sarc(128)))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right_concat_mod32(y, hide(128))
    }, map2(sarc(hide(128))))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right_concat_mod32(y, 256)
    }, map2(sarc(256)))
    test_int32x4_binary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_all_right_concat_mod32(y, hide(256))
    }, map2(sarc(hide(256))))
    let usarc = function(shift: uint64) -> (uint32, uint32) -> uint32 {
        return function(x: uint32, y: uint32) -> uint32 {
            return (concat_uint32s(y, x) >> (shift % 32)) as uint32
        }
    }
    test_uint32x4_binary(t, function(x: archsimd::Uint32x4, y: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right_concat_mod32(y, 2)
    }, map2(usarc(2)))
    test_uint32x4_binary(t, function(x: archsimd::Uint32x4, y: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right_concat_mod32(y, hide(2))
    }, map2(usarc(hide(2))))
    test_uint32x4_binary(t, function(x: archsimd::Uint32x4, y: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right_concat_mod32(y, 128)
    }, map2(usarc(128)))
    test_uint32x4_binary(t, function(x: archsimd::Uint32x4, y: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_all_right_concat_mod32(y, hide(128))
    }, map2(usarc(hide(128))))
}

export function test_shift_concat(mutable t: &testing::T) {
    if not archsimd::x86.avx512_vbmi2() {
        t.common.skip("requires AVX512-VBMI2")
    }
    test_int32x4_ternary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4, z: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_left_concat_mod32(y, z.as_uint32x4())
    }, map3(function(x: int32, y: int32, z: int32) -> int32 {
        return (concat_int32s(x, y) >> (32 - (z as uint32) % 32)) as int32
    }))
    test_int32x4_ternary(t, function(x: archsimd::Int32x4, y: archsimd::Int32x4, z: archsimd::Int32x4) -> archsimd::Int32x4 {
        return x.shift_right_concat_mod32(y, z.as_uint32x4())
    }, map3(function(x: int32, y: int32, z: int32) -> int32 {
        return (concat_int32s(y, x) >> ((z as uint32) % 32)) as int32
    }))
    test_uint32x4_ternary(t, function(x: archsimd::Uint32x4, y: archsimd::Uint32x4, z: archsimd::Uint32x4) -> archsimd::Uint32x4 {
        return x.shift_right_concat_mod32(y, z)
    }, map3(function(x: uint32, y: uint32, z: uint32) -> uint32 {
        return (concat_uint32s(y, x) >> (z % 32)) as uint32
    }))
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
        if not archsimd::x86.avx() {
            t.common.skip("requires AVX")
        }
        for shift in [0, 2, 16, 20, 32, 128] {
            t.common.log("shift", shift)
            test_uint8x16_binary(t, function(x: archsimd::Uint8x16, y: archsimd::Uint8x16) -> archsimd::Uint8x16 {
                return x.concat_shift_bytes_right(y, shift)
            }, csbr(shift))
            test_uint8x16_binary(t, function(x: archsimd::Uint8x16, y: archsimd::Uint8x16) -> archsimd::Uint8x16 {
                return x.concat_shift_bytes_right(y, hide(shift))
            }, csbr(hide(shift)))
        }
    })
    t.run("Uint8x32", function(mutable t: &testing::T) {
        if not archsimd::x86.avx2() {
            t.common.skip("requires AVX2")
        }
        for shift in [0, 2, 16, 20, 32, 128] {
            t.common.log("shift", shift)
            test_uint8x32_binary(t, function(x: archsimd::Uint8x32, y: archsimd::Uint8x32) -> archsimd::Uint8x32 {
                return x.concat_shift_bytes_right_grouped(y, shift)
            }, grouped2(csbr(shift)))
            test_uint8x32_binary(t, function(x: archsimd::Uint8x32, y: archsimd::Uint8x32) -> archsimd::Uint8x32 {
                return x.concat_shift_bytes_right_grouped(y, hide(shift))
            }, grouped2(csbr(hide(shift))))
        }
    })
    t.run("Uint8x64", function(mutable t: &testing::T) {
        if not archsimd::x86.avx512() {
            t.common.skip("requires AVX512")
        }
        for shift in [0, 2, 16, 20, 32, 128] {
            t.common.log("shift", shift)
            test_uint8x64_binary(t, function(x: archsimd::Uint8x64, y: archsimd::Uint8x64) -> archsimd::Uint8x64 {
                return x.concat_shift_bytes_right_grouped(y, shift)
            }, grouped2(csbr(shift)))
            test_uint8x64_binary(t, function(x: archsimd::Uint8x64, y: archsimd::Uint8x64) -> archsimd::Uint8x64 {
                return x.concat_shift_bytes_right_grouped(y, hide(shift))
            }, grouped2(csbr(hide(shift))))
        }
    })
}

export function test_shift_all_amd64(t: &testing::T) {
    if archsimd::x86.avx2() {
        test_int16x16_shift_all(t, archsimd::int16x16.shift_all_left, shift_all_left_slice<int16>)
        test_int32x8_shift_all(t, archsimd::int32x8.shift_all_left, shift_all_left_slice<int32>)
        test_int64x4_shift_all(t, archsimd::int64x4.shift_all_left, shift_all_left_slice<int64>)
        test_uint16x16_shift_all(t, archsimd::uint16x16.shift_all_left, shift_all_left_slice<uint16>)
        test_uint32x8_shift_all(t, archsimd::uint32x8.shift_all_left, shift_all_left_slice<uint32>)
        test_uint64x4_shift_all(t, archsimd::uint64x4.shift_all_left, shift_all_left_slice<uint64>)
        test_int16x16_shift_all(t, archsimd::int16x16.shift_all_right, shift_all_right_slice<int16>)
        test_int32x8_shift_all(t, archsimd::int32x8.shift_all_right, shift_all_right_slice<int32>)
        test_uint16x16_shift_all(t, archsimd::uint16x16.shift_all_right, shift_all_right_slice<uint16>)
        test_uint32x8_shift_all(t, archsimd::uint32x8.shift_all_right, shift_all_right_slice<uint32>)
        test_uint64x4_shift_all(t, archsimd::uint64x4.shift_all_right, shift_all_right_slice<uint64>)
    }
    if archsimd::x86.avx512() {
        test_int16x32_shift_all(t, archsimd::int16x32.shift_all_left, shift_all_left_slice<int16>)
        test_int32x16_shift_all(t, archsimd::int32x16.shift_all_left, shift_all_left_slice<int32>)
        test_int64x8_shift_all(t, archsimd::int64x8.shift_all_left, shift_all_left_slice<int64>)
        test_uint16x32_shift_all(t, archsimd::uint16x32.shift_all_left, shift_all_left_slice<uint16>)
        test_uint32x16_shift_all(t, archsimd::uint32x16.shift_all_left, shift_all_left_slice<uint32>)
        test_uint64x8_shift_all(t, archsimd::uint64x8.shift_all_left, shift_all_left_slice<uint64>)
        test_int16x32_shift_all(t, archsimd::int16x32.shift_all_right, shift_all_right_slice<int16>)
        test_int32x16_shift_all(t, archsimd::int32x16.shift_all_right, shift_all_right_slice<int32>)
        test_int64x8_shift_all(t, archsimd::int64x8.shift_all_right, shift_all_right_slice<int64>)
        test_int64x4_shift_all(t, archsimd::int64x4.shift_all_right, shift_all_right_slice<int64>)
        test_uint16x32_shift_all(t, archsimd::uint16x32.shift_all_right, shift_all_right_slice<uint16>)
        test_uint32x16_shift_all(t, archsimd::uint32x16.shift_all_right, shift_all_right_slice<uint32>)
        test_uint64x8_shift_all(t, archsimd::uint64x8.shift_all_right, shift_all_right_slice<uint64>)
    }
}
