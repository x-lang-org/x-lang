// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/slicepart_wider_test.go
module simd_test

import simd.archsimd
import testing

export function test_part_int8x32(t: &testing::T) {
    let a: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let mutable b: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    {
        let mutable i = 32
        while i >= 0 {
            let (u, _) = archsimd::load_int8x32_part(a[..<i])
            let c = ([int8])::with_length_and_capacity(32, 32)
            u.store(c)
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

function x_test_part_uint8x16(t: &testing::T) {
    let a: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let mutable b: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    {
        let mutable i = 16
        while i >= 0 {
            let (u, _) = archsimd::load_uint8x16_part(a[..<i])
            let c = ([uint8])::with_length_and_capacity(32, 32)
            u.store(c)
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

export function test_part_uint8x32(t: &testing::T) {
    let a: [uint8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let mutable b: [uint8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    {
        let mutable i = 32
        while i >= 0 {
            let (u, _) = archsimd::load_uint8x32_part(a[..<i])
            let c = ([uint8])::with_length_and_capacity(32, 32)
            u.store(c)
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

function x_test_part_int16x8(t: &testing::T) {
    let a: [int16] = [1, 2, 3, 4, 5, 6, 7, 8]
    let mutable b: [int16] = [1, 2, 3, 4, 5, 6, 7, 8]
    {
        let mutable i = 8
        while i >= 0 {
            let (u, _) = archsimd::load_int16x8_part(a[..<i])
            let c = ([int16])::with_length_and_capacity(16, 16)
            u.store(c)
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

export function test_part_int16x16(t: &testing::T) {
    let a: [int16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let mutable b: [int16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    {
        let mutable i = 16
        while i >= 0 {
            let (u, _) = archsimd::load_int16x16_part(a[..<i])
            let c = ([int16])::with_length_and_capacity(16, 16)
            u.store(c)
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

function x_test_slices_part_store_int8x16(t: &testing::T) {
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let mutable b: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    {
        let mutable i = 16
        while i >= 0 {
            let v = archsimd::load_int8x16(a)
            let c = ([int8])::with_length_and_capacity(32, 32)
            v.store_part(c[..<i])
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

function x_test_slices_part_store_int16x8(t: &testing::T) {
    let a: [int16] = [1, 2, 3, 4, 5, 6, 7, 8]
    let mutable b: [int16] = [1, 2, 3, 4, 5, 6, 7, 8]
    {
        let mutable i = 8
        while i >= 0 {
            let v = archsimd::load_int16x8(a)
            let c = ([int16])::with_length_and_capacity(32, 32)
            v.store_part(c[..<i])
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

export function test_slices_part_store_int16x16(t: &testing::T) {
    let a: [int16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let mutable b: [int16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    {
        let mutable i = 16
        while i >= 0 {
            let v = archsimd::load_int16x16(a)
            let c = ([int16])::with_length_and_capacity(32, 32)
            v.store_part(c[..<i])
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

function x_test_slices_part_store_uint8x16(t: &testing::T) {
    let a: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let mutable b: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    {
        let mutable i = 16
        while i >= 0 {
            let v = archsimd::load_uint8x16(a)
            let c = ([uint8])::with_length_and_capacity(32, 32)
            v.store_part(c[..<i])
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

export function test_slices_part_store_uint16x16(t: &testing::T) {
    let a: [uint16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let mutable b: [uint16] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    {
        let mutable i = 16
        while i >= 0 {
            let v = archsimd::load_uint16x16(a)
            let c = ([uint16])::with_length_and_capacity(32, 32)
            v.store_part(c[..<i])
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

export function test_slices_part_store_uint8x32(t: &testing::T) {
    let a: [uint8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let mutable b: [uint8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    {
        let mutable i = 32
        while i >= 0 {
            let v = archsimd::load_uint8x32(a)
            let c = ([uint8])::with_length_and_capacity(32, 32)
            v.store_part(c[..<i])
            check_slices(t, c, b)
            if i > 0 {
                b[i - 1] = 0
            }
            i -= 1
        }
    }
}

export function test_part_uint64(mutable t: &testing::T) {
    let l = 4
    let c: [uint64] = [1, 2, 3, 4, 5, 86, 86, 86, 86]
    let a = c[..<l + 1]
    for i in 0..<a.length() {
        let e = a[i..]
        let (v, _) = archsimd::load_uint64x4_part(e)
        let mutable d = ([uint64])::with_length(l)
        {
            let mutable j = 0
            while j < e.length() and j < d.length() {
                d[j] = e[j]
                j += 1
            }
        }
        let b = ([uint64])::with_length(l)
        v.store(b)
        check_slices(t, d, b)
        let mutable f = ([uint64])::with_length(l + 1)
        for i in 0..<f.length() {
            f[i] = 99
        }
        v.store_part(f[..<e.length()])
        if e.length() < b.length() {
            check_slices(t, f, b[..<e.length()])
        } else {
            check_slices(t, f, b)
        }
        {
            let mutable i = e.length()
            while i < f.length() {
                if f[i] != 99 {
                    t.common.errorf("StorePart altered f[%d], expected 99, saw %d", i, f[i])
                }
                i += 1
            }
        }
    }
}

export function test_part_float32(mutable t: &testing::T) {
    let l = 8
    let c: [float32] = [1, 2, 3, 4, 5, 6, 7, 8, 86, 86, 86, 86]
    let a = c[..<l + 1]
    for i in 0..<a.length() {
        let e = a[i..]
        let (v, _) = archsimd::load_float32x8_part(e)
        let mutable d = ([float32])::with_length(l)
        {
            let mutable j = 0
            while j < e.length() and j < d.length() {
                d[j] = e[j]
                j += 1
            }
        }
        let b = ([float32])::with_length(l)
        v.store(b)
        check_slices(t, d, b)
        let mutable f = ([float32])::with_length(l + 1)
        for i in 0..<f.length() {
            f[i] = 99
        }
        v.store_part(f[..<e.length()])
        if e.length() < b.length() {
            check_slices(t, f, b[..<e.length()])
        } else {
            check_slices(t, f, b)
        }
        {
            let mutable i = e.length()
            while i < f.length() {
                if f[i] != 99 {
                    t.common.errorf("StorePart altered f[%d], expected 99, saw %v", i, f[i])
                }
                i += 1
            }
        }
    }
}

export function test_part_int64(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let l = 8
    let c: [int64] = [1, 2, 3, 4, 5, 6, 7, 8, 86, 86, 86, 86]
    let a = c[..<l + 1]
    for i in 0..<a.length() {
        let e = a[i..]
        let (v, _) = archsimd::load_int64x8_part(e)
        let mutable d = ([int64])::with_length(l)
        {
            let mutable j = 0
            while j < e.length() and j < d.length() {
                d[j] = e[j]
                j += 1
            }
        }
        let b = ([int64])::with_length(l)
        v.store(b)
        check_slices_log_input(t, b, d, 0.0, function() {
            t.common.helper()
            t.common.logf("Len(e)=%d", e.length())
        })
        let mutable f = ([int64])::with_length(l + 1)
        for i in 0..<f.length() {
            f[i] = 99
        }
        v.store_part(f[..<e.length()])
        if e.length() < b.length() {
            check_slices(t, f, b[..<e.length()])
        } else {
            check_slices(t, f, b)
        }
        {
            let mutable i = e.length()
            while i < f.length() {
                if f[i] != 99 {
                    t.common.errorf("StorePart altered f[%d], expected 99, saw %v", i, f[i])
                }
                i += 1
            }
        }
    }
}

export function test_store_part_return_values_wider(t: &testing::T) {
    test_store_part_return_value<int8, archsimd::Int8x32>(t)
    test_store_part_return_value<uint8, archsimd::Uint8x32>(t)
    test_store_part_return_value<int16, archsimd::Int16x16>(t)
    test_store_part_return_value<uint16, archsimd::Uint16x16>(t)
    test_store_part_return_value<int32, archsimd::Int32x8>(t)
    test_store_part_return_value<uint32, archsimd::Uint32x8>(t)
    test_store_part_return_value<int64, archsimd::Int64x4>(t)
    test_store_part_return_value<uint64, archsimd::Uint64x4>(t)
    test_store_part_return_value<float32, archsimd::Float32x8>(t)
    test_store_part_return_value<float, archsimd::Float64x4>(t)
    if archsimd::x86.avx512() {
        test_store_part_return_value<int8, archsimd::Int8x64>(t)
        test_store_part_return_value<uint8, archsimd::Uint8x64>(t)
        test_store_part_return_value<int16, archsimd::Int16x32>(t)
        test_store_part_return_value<uint16, archsimd::Uint16x32>(t)
        test_store_part_return_value<int32, archsimd::Int32x16>(t)
        test_store_part_return_value<uint32, archsimd::Uint32x16>(t)
        test_store_part_return_value<int64, archsimd::Int64x8>(t)
        test_store_part_return_value<uint64, archsimd::Uint64x8>(t)
        test_store_part_return_value<float32, archsimd::Float32x16>(t)
        test_store_part_return_value<float, archsimd::Float64x8>(t)
    }
}
