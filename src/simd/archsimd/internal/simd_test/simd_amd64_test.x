// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/simd_amd64_test.go
module simd_test

import fmt
import os
import simd.archsimd
import slices
import testing
import unsafe

export function test_main(mutable m: &testing::M) {
    if not archsimd::x86.avx() {
        fmt::fprintln(os::stderr, "Skipping tests: AVX is not available")
        os::exit(0)
    }
    os::exit(m.run())
}

export function test_permute(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let x: [int64] = [1, 2, 3, 4, 5, 6, 7, 8]
    let indices: [uint64] = [7, 6, 5, 4, 3, 2, 1, 0]
    let want: [int64] = [8, 7, 6, 5, 4, 3, 2, 1]
    let got = ([int64])::with_length(8)
    archsimd::load_int64x8(x).permute(archsimd::load_uint64x8(indices)).store(got)
    check_slices(t, got, want)
}

export function test_permute_or_zero(t: &testing::T) {
    let x: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let indices: [int8] = [7, 6, 5, 4, 3, 2, 1, 0, -1, 8, -1, 9, -1, 10, -1, 11]
    let want: [uint8] = [8, 7, 6, 5, 4, 3, 2, 1, 0, 9, 0, 10, 0, 11, 0, 12]
    let got = ([uint8])::with_length(x.length())
    archsimd::load_uint8x16(x).permute_or_zero(archsimd::load_int8x16(indices)).store(got)
    check_slices(t, got, want)
}

export function test_concat_permute(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let x: [int64] = [1, 2, 3, 4, 5, 6, 7, 8]
    let y: [int64] = [-1, -2, -3, -4, -5, -6, -7, -8]
    let indices: [uint64] = [7 + 8, 6, 5 + 8, 4, 3 + 8, 2, 1 + 8, 0]
    let want: [int64] = [-8, 7, -6, 5, -4, 3, -2, 1]
    let got = ([int64])::with_length(8)
    archsimd::load_int64x8(x).concat_permute(archsimd::load_int64x8(y), archsimd::load_uint64x8(indices)).store(got)
    check_slices(t, got, want)
}

export function test_compress(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let v1234 = archsimd::load_int32x4([1, 2, 3, 4])
    let v2400 = v1234.compress(archsimd::mask32x4_from_bits(0b1010))
    let got = ([int32])::with_length(4)
    v2400.store(got)
    let want: [int32] = [2, 4, 0, 0]
    if not slices::equal(got, want) {
        t.common.errorf("want and got differ, want=%v, got=%v", want, got)
    }
}

export function test_expand(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let v3400 = archsimd::load_int32x4([3, 4, 0, 0])
    let v2400 = v3400.expand(archsimd::mask32x4_from_bits(0b1010))
    let got = ([int32])::with_length(4)
    v2400.store(got)
    let want: [int32] = [0, 3, 0, 4]
    if not slices::equal(got, want) {
        t.common.errorf("want and got differ, want=%v, got=%v", want, got)
    }
}

export function test_slices_int8(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let a: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let v = archsimd::load_int8x32(a)
    let b = ([int8])::with_length_and_capacity(32, 32)
    v.store(b)
    check_slices(t, a, b)
}

export function test_slices_int8_too_short_load(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw EXPECTED panic %v", r)
            } else {
                t.common.errorf("Did not see expected panic")
            }
        }
    }()
    let a: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31
    ]
    let v = archsimd::load_int8x32(a)
    let b = ([int8])::with_length_and_capacity(32, 32)
    v.store(b)
    check_slices(t, a, b)
}

export function test_slices_int8_too_short_store(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw EXPECTED panic %v", r)
            } else {
                t.common.errorf("Did not see expected panic")
            }
        }
    }()
    let a: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let v = archsimd::load_int8x32(a)
    let b = ([int8])::with_length(31)
    v.store(b)
    check_slices(t, a, b)
}

export function test_slices_float64(mutable t: &testing::T) {
    let a = [1, 2, 3, 4, 5, 6, 7, 8]
    let v = archsimd::load_float64x4(a)
    let b = ([float])::with_length_and_capacity(4, 4)
    v.store(b)
    for i in 0..<b.length() {
        if a[i] != b[i] {
            t.common.errorf("a and b differ at index %d, a=%f, b=%f", i, a[i], b[i])
        }
    }
}

// TODO: try to reduce this test to be smaller.
export function test_merge_locals(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    test_merge_localswrapper(t, archsimd::int64x4.add)
}

//go:noinline
function force_spill() {
}

function test_merge_localswrapper(mutable t: &testing::T, op: (archsimd::Int64x4, archsimd::Int64x4) -> archsimd::Int64x4) {
    t.common.helper()
    let s0: [int64] = [0, 1, 2, 3]
    let s1: [int64] = [-1, 0, -1, 0]
    let want: [int64] = [-1, 1, 1, 3]
    let v = archsimd::load_int64x4(s0)
    let m = archsimd::load_int64x4(s1)
    force_spill()
    let got = ([int64])::with_length(4)
    let gotv = op(v, m)
    gotv.store(got)
    for i in 0..<want.length() {
        if not (got[i] == want[i]) {
            t.common.errorf("Result at %d incorrect: want %v, got %v", i, want[i], got[i])
        }
    }
}

export function test_bit_mask_from_bits(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let mutable results = ([int64; 2])::zero()
    let want: [int64; 2] = [0, 6]
    let m = archsimd::mask64x2_from_bits(0b10)
    archsimd::load_int64x2([1, 2]).add(archsimd::load_int64x2([3, 4])).masked(m).store_array(&results)
    for i in 0..<2 {
        if results[i] != want[i] {
            t.common.errorf("Result at %d incorrect: want %v, got %v", i, want[i], results[i])
        }
    }
}

let mask_for_test_bit_mask_from_bits_load = 0b10 as uint8

export function test_bit_mask_from_bits_load(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let mutable results = ([int64; 2])::zero()
    let want: [int64; 2] = [0, 6]
    let m = archsimd::mask64x2_from_bits(mask_for_test_bit_mask_from_bits_load)
    archsimd::load_int64x2([1, 2]).add(archsimd::load_int64x2([3, 4])).masked(m).store_array(&results)
    for i in 0..<2 {
        if results[i] != want[i] {
            t.common.errorf("Result at %d incorrect: want %v, got %v", i, want[i], results[i])
        }
    }
}

export function test_bit_mask_to_bits(mutable t: &testing::T) {
    let int8s: [int8] = [
        0, 1, 1, 0, 0, 1, 0, 1, 1, 0, 1, 1, 0, 0, 1, 0, 1, 0, 0, 1, 1, 0, 1, 0, 0, 1, 1, 0, 0, 1,
        0, 1, 1, 0, 0, 1, 0, 1, 1, 0, 0, 1, 0, 1, 1, 0, 0, 1, 1, 0, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0,
        1, 0, 0, 1
    ]
    let mutable int16s = ([int16])::with_length(32)
    for i in 0..<int16s.length() {
        int16s[i] = int8s[i] as int16
    }
    let mutable int32s = ([int32])::with_length(16)
    for i in 0..<int32s.length() {
        int32s[i] = int8s[i] as int32
    }
    let mutable int64s = ([int64])::with_length(8)
    for i in 0..<int64s.length() {
        int64s[i] = int8s[i] as int64
    }
    let mutable want64 = 0 as uint64
    for i in 0..<int8s.length() {
        want64 |= (int8s[i] as uint64) << i
    }
    let want32 = want64 as uint32
    let want16 = want64 as uint16
    let want8 = want64 as uint8
    let want4 = want8 & 0b1111
    let want2 = want4 & 0b11
    {
        let v = archsimd::load_int8x16(int8s[..<16]).to_mask().to_bits()
        if v != want16 {
            t.common.errorf("want %b, got %b", want16, v)
        }
    }
    {
        let v = archsimd::load_int32x4(int32s[..<4]).to_mask().to_bits()
        if v != want4 {
            t.common.errorf("want %b, got %b", want4, v)
        }
    }
    {
        let v = archsimd::load_int32x8(int32s[..<8]).to_mask().to_bits()
        if v != want8 {
            t.common.errorf("want %b, got %b", want8, v)
        }
    }
    {
        let v = archsimd::load_int64x2(int64s[..<2]).to_mask().to_bits()
        if v != want2 {
            t.common.errorf("want %b, got %b", want2, v)
        }
    }
    {
        let v = archsimd::load_int64x4(int64s[..<4]).to_mask().to_bits()
        if v != want4 {
            t.common.errorf("want %b, got %b", want4, v)
        }
    }
    if archsimd::x86.avx2() {
        {
            let v = archsimd::load_int8x32(int8s[..<32]).to_mask().to_bits()
            if v != want32 {
                t.common.errorf("want %b, got %b", want32, v)
            }
        }
    }
    if archsimd::x86.avx512() {
        {
            let v = archsimd::load_int8x64(int8s).to_mask().to_bits()
            if v != want64 {
                t.common.errorf("want %b, got %b", want64, v)
            }
        }
        {
            let v = archsimd::load_int16x8(int16s[..<8]).to_mask().to_bits()
            if v != want8 {
                t.common.errorf("want %b, got %b", want8, v)
            }
        }
        {
            let v = archsimd::load_int16x16(int16s[..<16]).to_mask().to_bits()
            if v != want16 {
                t.common.errorf("want %b, got %b", want16, v)
            }
        }
        {
            let v = archsimd::load_int16x32(int16s).to_mask().to_bits()
            if v != want32 {
                t.common.errorf("want %b, got %b", want32, v)
            }
        }
        {
            let v = archsimd::load_int32x16(int32s).to_mask().to_bits()
            if v != want16 {
                t.common.errorf("want %b, got %b", want16, v)
            }
        }
        {
            let v = archsimd::load_int64x8(int64s).to_mask().to_bits()
            if v != want8 {
                t.common.errorf("want %b, got %b", want8, v)
            }
        }
    }
}

let mutable mask_for_test_bit_mask_from_bits_store: uint8 = 0

export function test_bit_mask_to_bits_store(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    mask_for_test_bit_mask_from_bits_store = archsimd::load_int16x8([1, 0, 1, 0, 0, 0, 0, 0]).to_mask().to_bits()
    if mask_for_test_bit_mask_from_bits_store != 0b101 {
        t.common.errorf("Want 0b101, got %b", mask_for_test_bit_mask_from_bits_store)
    }
}

export function test_merge_float(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let k = ([int64])::with_length_and_capacity(4, 4)
    let s = ([float])::with_length_and_capacity(4, 4)
    let a = archsimd::load_float64x4([1, 2, 3, 4])
    let b = archsimd::load_float64x4([4, 2, 3, 1])
    let g = a.greater(b)
    g.to_int64x4().store(k)
    let c = a.merge(b, g)
    c.store(s)
    check_slices<int64>(t, k, [0, 0, 0, -1])
    check_slices<float>(t, s, [4, 2, 3, 4])
}

export function test_if_else_float(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let k = ([int64])::with_length_and_capacity(4, 4)
    let s = ([float])::with_length_and_capacity(4, 4)
    let a = archsimd::load_float64x4([1, 2, 3, 4])
    let b = archsimd::load_float64x4([4, 2, 3, 1])
    let g = a.greater(b)
    g.to_int64x4().store(k)
    let c = a.if_else(g, b)
    c.store(s)
    check_slices<int64>(t, k, [0, 0, 0, -1])
    check_slices<float>(t, s, [4, 2, 3, 4])
}

export function test_merge_float512(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let k = ([int64])::with_length_and_capacity(8, 8)
    let s = ([float])::with_length_and_capacity(8, 8)
    let a = archsimd::load_float64x8([1, 2, 3, 4, 5, 6, 7, 8])
    let b = archsimd::load_float64x8([8, 7, 6, 5, 4, 2, 3, 1])
    let g = a.greater(b)
    g.to_int64x8().store(k)
    let c = a.merge(b, g)
    let d = a.masked(g)
    check_slices<int64>(t, k, [0, 0, 0, 0, -1, -1, -1, -1])
    c.store(s)
    check_slices<float>(t, s, [8, 7, 6, 5, 5, 6, 7, 8])
    d.store(s)
    check_slices<float>(t, s, [0, 0, 0, 0, 5, 6, 7, 8])
}

export function test_if_else_float512(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let k = ([int64])::with_length_and_capacity(8, 8)
    let s = ([float])::with_length_and_capacity(8, 8)
    let a = archsimd::load_float64x8([1, 2, 3, 4, 5, 6, 7, 8])
    let b = archsimd::load_float64x8([8, 7, 6, 5, 4, 2, 3, 1])
    let g = a.greater(b)
    g.to_int64x8().store(k)
    let c = a.if_else(g, b)
    let d = a.masked(g)
    check_slices<int64>(t, k, [0, 0, 0, 0, -1, -1, -1, -1])
    c.store(s)
    check_slices<float>(t, s, [8, 7, 6, 5, 5, 6, 7, 8])
    d.store(s)
    check_slices<float>(t, s, [0, 0, 0, 0, 5, 6, 7, 8])
}

let ro: uint64 = 2

let ro_big: uint64 = 1024 + 2

export function test_rotate_all_variable(mutable t: &testing::T) {
    let got = ([int32])::with_length(4)
    archsimd::load_int32x4([0b11, 0b11, 0b11, 0b11]).rotate_all_left(ro).store(got)
    for v in got {
        if v != 0b1100 {
            t.common.errorf("Want 0b1100, got %b", v)
        }
    }
    archsimd::load_int32x4([0b11, 0b11, 0b11, 0b11]).rotate_all_left(ro_big).store(got)
    for v in got {
        if v != 0b1100 {
            t.common.errorf("Want 0b1100, got %b", v)
        }
    }
}

export function test_rotate_all_const(mutable t: &testing::T) {
    let got = ([int32])::with_length(4)
    archsimd::load_int32x4([0b11, 0b11, 0b11, 0b11]).rotate_all_left(2).store(got)
    for v in got {
        if v != 0b1100 {
            t.common.errorf("Want 0b1100, got %b", v)
        }
    }
}

export function test_broadcast_float32x8(t: &testing::T) {
    let s = ([float32])::with_length_and_capacity(8, 8)
    archsimd::broadcast_float32x8(123456789).store(s)
    check_slices(t, s, [123456789, 123456789, 123456789, 123456789, 123456789, 123456789, 123456789, 123456789])
}

export function test_broadcast_int8x32(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let s = ([int8])::with_length_and_capacity(32, 32)
    archsimd::broadcast_int8x32(-123).store(s)
    check_slices(t, s, [
        -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123,
        -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123,
        -123, -123
    ])
}

export function test_mask_opt512(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let k = ([int64])::with_length_and_capacity(8, 8)
    let s = ([float])::with_length_and_capacity(8, 8)
    let a = archsimd::load_float64x8([2, 0, 2, 0, 2, 0, 2, 0])
    let b = archsimd::load_float64x8([1, 1, 1, 1, 1, 1, 1, 1])
    let c = archsimd::load_float64x8([1, 2, 3, 4, 5, 6, 7, 8])
    let d = archsimd::load_float64x8([2, 4, 6, 8, 10, 12, 14, 16])
    let g = a.greater(b)
    let e = c.add(d).masked(g)
    e.store(s)
    g.to_int64x8().store(k)
    check_slices<int64>(t, k, [-1, 0, -1, 0, -1, 0, -1, 0])
    check_slices<float>(t, s, [3, 0, 9, 0, 15, 0, 21, 0])
}

// flattened_transpose tranposes x and y, regarded as a pair of 2x2
// matrices, but then flattens the rows in order, i.e
// x: ABCD ==> a: A1B2
// y: 1234     b: C3D4
function flattened_transpose(x: archsimd::Int32x4, y: archsimd::Int32x4) -> (archsimd::Int32x4, archsimd::Int32x4) {
    return (x.interleave_lo(y), x.interleave_hi(y))
}

export function test_flattened_transpose(t: &testing::T) {
    let r = ([int32])::with_length_and_capacity(4, 4)
    let s = ([int32])::with_length_and_capacity(4, 4)
    let x = archsimd::load_int32x4([0xA, 0xB, 0xC, 0xD])
    let y = archsimd::load_int32x4([1, 2, 3, 4])
    let (a, b) = flattened_transpose(x, y)
    a.store(r)
    b.store(s)
    check_slices<int32>(t, r, [0xA, 1, 0xB, 2])
    check_slices<int32>(t, s, [0xC, 3, 0xD, 4])
}

export function test_clear_avx_upper_bits(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let r = ([int64])::with_length(4)
    let s = ([int64])::with_length(4)
    let x = archsimd::load_int64x4([10, 20, 30, 40])
    let y = archsimd::load_int64x4([1, 2, 3, 4])
    x.add(y).store(r)
    archsimd::clear_avx_upper_bits()
    x.sub(y).store(s)
    check_slices<int64>(t, r, [11, 22, 33, 44])
    check_slices<int64>(t, s, [9, 18, 27, 36])
}

export function test_leading_zeros(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let src: [uint64] = [0b1111, 0]
    let want: [uint64] = [60, 64]
    let got = ([uint64])::with_length(2)
    archsimd::load_uint64x2(src).leading_zeros().store(got)
    for i in 0..<2 {
        if want[i] != got[i] {
            t.common.errorf("Result incorrect at %d: want %d, got %d", i, want[i], got[i])
        }
    }
}

export function test_is_zero(mutable t: &testing::T) {
    let v1 = archsimd::load_uint64x2([0, 1])
    let v2 = archsimd::load_uint64x2([0, 0])
    if v1.is_zero() {
        t.common.errorf("Result incorrect, want false, got true")
    }
    if not v2.is_zero() {
        t.common.errorf("Result incorrect, want true, got false")
    }
    if not v1.and(v2).is_zero() {
        t.common.errorf("Result incorrect, want true, got false")
    }
    if v1.and_not(v2).is_zero() {
        t.common.errorf("Result incorrect, want false, got true")
    }
    if not v2.and(v1).is_zero() {
        t.common.errorf("Result incorrect, want true, got false")
    }
    if not v2.and_not(v1).is_zero() {
        t.common.errorf("Result incorrect, want true, got false")
    }
}

export function test_select4_from_pair_const(t: &testing::T) {
    let x = archsimd::load_int32x4([0, 1, 2, 3])
    let y = archsimd::load_int32x4([4, 5, 6, 7])
    let llll = x.concat_permute_scalars(0, 1, 2, 3, y)
    let hhhh = x.concat_permute_scalars(4, 5, 6, 7, y)
    let llhh = x.concat_permute_scalars(0, 1, 6, 7, y)
    let hhll = x.concat_permute_scalars(6, 7, 0, 1, y)
    let lllh = x.concat_permute_scalars(0, 1, 2, 7, y)
    let llhl = x.concat_permute_scalars(0, 1, 7, 2, y)
    let lhll = x.concat_permute_scalars(0, 7, 1, 2, y)
    let hlll = x.concat_permute_scalars(7, 0, 1, 2, y)
    let hhhl = x.concat_permute_scalars(4, 5, 6, 0, y)
    let hhlh = x.concat_permute_scalars(4, 5, 0, 6, y)
    let hlhh = x.concat_permute_scalars(4, 0, 5, 6, y)
    let lhhh = x.concat_permute_scalars(0, 4, 5, 6, y)
    let lhlh = x.concat_permute_scalars(0, 4, 1, 5, y)
    let hlhl = x.concat_permute_scalars(4, 0, 5, 1, y)
    let lhhl = x.concat_permute_scalars(0, 4, 5, 1, y)
    let hllh = x.concat_permute_scalars(4, 0, 1, 5, y)
    let r = ([int32])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Int32x4, a: int32, b: int32, c: int32, d: int32) {
        v.store(r)
        check_slices<int32>(t, r, [a, b, c, d])
    }
    foo(llll, 0, 1, 2, 3)
    foo(hhhh, 4, 5, 6, 7)
    foo(llhh, 0, 1, 6, 7)
    foo(hhll, 6, 7, 0, 1)
    foo(lllh, 0, 1, 2, 7)
    foo(llhl, 0, 1, 7, 2)
    foo(lhll, 0, 7, 1, 2)
    foo(hlll, 7, 0, 1, 2)
    foo(hhhl, 4, 5, 6, 0)
    foo(hhlh, 4, 5, 0, 6)
    foo(hlhh, 4, 0, 5, 6)
    foo(lhhh, 0, 4, 5, 6)
    foo(lhlh, 0, 4, 1, 5)
    foo(hlhl, 4, 0, 5, 1)
    foo(lhhl, 0, 4, 5, 1)
    foo(hllh, 4, 0, 1, 5)
}

//go:noinline
function select_from_pair_int32x4(x: archsimd::Int32x4, a: uint8, b: uint8, c: uint8, d: uint8, y: archsimd::Int32x4) -> archsimd::Int32x4 {
    return x.concat_permute_scalars(a, b, c, d, y)
}

export function test_select4_from_pair_var(t: &testing::T) {
    let x = archsimd::load_int32x4([0, 1, 2, 3])
    let y = archsimd::load_int32x4([4, 5, 6, 7])
    let llll = select_from_pair_int32x4(x, 0, 1, 2, 3, y)
    let hhhh = select_from_pair_int32x4(x, 4, 5, 6, 7, y)
    let llhh = select_from_pair_int32x4(x, 0, 1, 6, 7, y)
    let hhll = select_from_pair_int32x4(x, 6, 7, 0, 1, y)
    let lllh = select_from_pair_int32x4(x, 0, 1, 2, 7, y)
    let llhl = select_from_pair_int32x4(x, 0, 1, 7, 2, y)
    let lhll = select_from_pair_int32x4(x, 0, 7, 1, 2, y)
    let hlll = select_from_pair_int32x4(x, 7, 0, 1, 2, y)
    let hhhl = select_from_pair_int32x4(x, 4, 5, 6, 0, y)
    let hhlh = select_from_pair_int32x4(x, 4, 5, 0, 6, y)
    let hlhh = select_from_pair_int32x4(x, 4, 0, 5, 6, y)
    let lhhh = select_from_pair_int32x4(x, 0, 4, 5, 6, y)
    let lhlh = select_from_pair_int32x4(x, 0, 4, 1, 5, y)
    let hlhl = select_from_pair_int32x4(x, 4, 0, 5, 1, y)
    let lhhl = select_from_pair_int32x4(x, 0, 4, 5, 1, y)
    let hllh = select_from_pair_int32x4(x, 4, 0, 1, 5, y)
    let r = ([int32])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Int32x4, a: int32, b: int32, c: int32, d: int32) {
        v.store(r)
        check_slices<int32>(t, r, [a, b, c, d])
    }
    foo(llll, 0, 1, 2, 3)
    foo(hhhh, 4, 5, 6, 7)
    foo(llhh, 0, 1, 6, 7)
    foo(hhll, 6, 7, 0, 1)
    foo(lllh, 0, 1, 2, 7)
    foo(llhl, 0, 1, 7, 2)
    foo(lhll, 0, 7, 1, 2)
    foo(hlll, 7, 0, 1, 2)
    foo(hhhl, 4, 5, 6, 0)
    foo(hhlh, 4, 5, 0, 6)
    foo(hlhh, 4, 0, 5, 6)
    foo(lhhh, 0, 4, 5, 6)
    foo(lhlh, 0, 4, 1, 5)
    foo(hlhl, 4, 0, 5, 1)
    foo(lhhl, 0, 4, 5, 1)
    foo(hllh, 4, 0, 1, 5)
}

export function test_select4_from_pair_const_grouped(t: &testing::T) {
    let x = archsimd::load_float32x8([0, 1, 2, 3, 10, 11, 12, 13])
    let y = archsimd::load_float32x8([4, 5, 6, 7, 14, 15, 16, 17])
    let llll = x.concat_permute_scalars_grouped(0, 1, 2, 3, y)
    let hhhh = x.concat_permute_scalars_grouped(4, 5, 6, 7, y)
    let llhh = x.concat_permute_scalars_grouped(0, 1, 6, 7, y)
    let hhll = x.concat_permute_scalars_grouped(6, 7, 0, 1, y)
    let lllh = x.concat_permute_scalars_grouped(0, 1, 2, 7, y)
    let llhl = x.concat_permute_scalars_grouped(0, 1, 7, 2, y)
    let lhll = x.concat_permute_scalars_grouped(0, 7, 1, 2, y)
    let hlll = x.concat_permute_scalars_grouped(7, 0, 1, 2, y)
    let hhhl = x.concat_permute_scalars_grouped(4, 5, 6, 0, y)
    let hhlh = x.concat_permute_scalars_grouped(4, 5, 0, 6, y)
    let hlhh = x.concat_permute_scalars_grouped(4, 0, 5, 6, y)
    let lhhh = x.concat_permute_scalars_grouped(0, 4, 5, 6, y)
    let lhlh = x.concat_permute_scalars_grouped(0, 4, 1, 5, y)
    let hlhl = x.concat_permute_scalars_grouped(4, 0, 5, 1, y)
    let lhhl = x.concat_permute_scalars_grouped(0, 4, 5, 1, y)
    let hllh = x.concat_permute_scalars_grouped(4, 0, 1, 5, y)
    let r = ([float32])::with_length_and_capacity(8, 8)
    let foo = function(v: archsimd::Float32x8, a: float32, b: float32, c: float32, d: float32) {
        v.store(r)
        check_slices<float32>(t, r, [a, b, c, d, 10 + a, 10 + b, 10 + c, 10 + d])
    }
    foo(llll, 0, 1, 2, 3)
    foo(hhhh, 4, 5, 6, 7)
    foo(llhh, 0, 1, 6, 7)
    foo(hhll, 6, 7, 0, 1)
    foo(lllh, 0, 1, 2, 7)
    foo(llhl, 0, 1, 7, 2)
    foo(lhll, 0, 7, 1, 2)
    foo(hlll, 7, 0, 1, 2)
    foo(hhhl, 4, 5, 6, 0)
    foo(hhlh, 4, 5, 0, 6)
    foo(hlhh, 4, 0, 5, 6)
    foo(lhhh, 0, 4, 5, 6)
    foo(lhlh, 0, 4, 1, 5)
    foo(hlhl, 4, 0, 5, 1)
    foo(lhhl, 0, 4, 5, 1)
    foo(hllh, 4, 0, 1, 5)
}

export function test_concat_permute_scalars_const_grouped_uint32x16(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let x = archsimd::load_uint32x16([0, 1, 2, 3, 10, 11, 12, 13, 20, 21, 22, 23, 30, 31, 32, 33])
    let y = archsimd::load_uint32x16([4, 5, 6, 7, 14, 15, 16, 17, 24, 25, 26, 27, 34, 35, 36, 37])
    let llll = x.concat_permute_scalars_grouped(0, 1, 2, 3, y)
    let hhhh = x.concat_permute_scalars_grouped(4, 5, 6, 7, y)
    let llhh = x.concat_permute_scalars_grouped(0, 1, 6, 7, y)
    let hhll = x.concat_permute_scalars_grouped(6, 7, 0, 1, y)
    let lllh = x.concat_permute_scalars_grouped(0, 1, 2, 7, y)
    let llhl = x.concat_permute_scalars_grouped(0, 1, 7, 2, y)
    let lhll = x.concat_permute_scalars_grouped(0, 7, 1, 2, y)
    let hlll = x.concat_permute_scalars_grouped(7, 0, 1, 2, y)
    let hhhl = x.concat_permute_scalars_grouped(4, 5, 6, 0, y)
    let hhlh = x.concat_permute_scalars_grouped(4, 5, 0, 6, y)
    let hlhh = x.concat_permute_scalars_grouped(4, 0, 5, 6, y)
    let lhhh = x.concat_permute_scalars_grouped(0, 4, 5, 6, y)
    let lhlh = x.concat_permute_scalars_grouped(0, 4, 1, 5, y)
    let hlhl = x.concat_permute_scalars_grouped(4, 0, 5, 1, y)
    let lhhl = x.concat_permute_scalars_grouped(0, 4, 5, 1, y)
    let hllh = x.concat_permute_scalars_grouped(4, 0, 1, 5, y)
    let r = ([uint32])::with_length_and_capacity(16, 16)
    let foo = function(v: archsimd::Uint32x16, a: uint32, b: uint32, c: uint32, d: uint32) {
        v.store(r)
        check_slices<uint32>(t, r, [
            a, b, c, d, 10 + a, 10 + b, 10 + c, 10 + d, 20 + a, 20 + b, 20 + c, 20 + d, 30 + a, 30 + b,
            30 + c, 30 + d
        ])
    }
    foo(llll, 0, 1, 2, 3)
    foo(hhhh, 4, 5, 6, 7)
    foo(llhh, 0, 1, 6, 7)
    foo(hhll, 6, 7, 0, 1)
    foo(lllh, 0, 1, 2, 7)
    foo(llhl, 0, 1, 7, 2)
    foo(lhll, 0, 7, 1, 2)
    foo(hlll, 7, 0, 1, 2)
    foo(hhhl, 4, 5, 6, 0)
    foo(hhlh, 4, 5, 0, 6)
    foo(hlhh, 4, 0, 5, 6)
    foo(lhhh, 0, 4, 5, 6)
    foo(lhlh, 0, 4, 1, 5)
    foo(hlhl, 4, 0, 5, 1)
    foo(lhhl, 0, 4, 5, 1)
    foo(hllh, 4, 0, 1, 5)
}

export function test_concat_permute128_scalars(t: &testing::T) {
    let x = archsimd::load_uint64x4([0, 1, 2, 3])
    let y = archsimd::load_uint64x4([4, 5, 6, 7])
    let aa = x.concat_permute128_scalars(0, 0, y)
    let ab = x.concat_permute128_scalars(0, 1, y)
    let bc = x.concat_permute128_scalars(1, 2, y)
    let cd = x.concat_permute128_scalars(2, 3, y)
    let da = x.concat_permute128_scalars(3, 0, y)
    let dc = x.concat_permute128_scalars(3, 2, y)
    let r = ([uint64])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Uint64x4, mutable a: uint64, mutable b: uint64) {
        (a, b) = (2 * a, 2 * b)
        v.store(r)
        check_slices<uint64>(t, r, [a, a + 1, b, b + 1])
    }
    foo(aa, 0, 0)
    foo(ab, 0, 1)
    foo(bc, 1, 2)
    foo(cd, 2, 3)
    foo(da, 3, 0)
    foo(dc, 3, 2)
}

export function test_concat_permute128_scalars_error(mutable t: &testing::T) {
    let x = archsimd::load_uint64x4([0, 1, 2, 3])
    let y = archsimd::load_uint64x4([4, 5, 6, 7])
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw expected panic %v", r)
            }
        }
    }()
    _ = x.concat_permute128_scalars(0, 4, y)
    t.common.errorf("Should have panicked")
}

//go:noinline
function select128_from_pair(x: archsimd::Uint64x4, lo: uint8, hi: uint8, y: archsimd::Uint64x4) -> archsimd::Uint64x4 {
    return x.concat_permute128_scalars(lo, hi, y)
}

export function test_concat_permute128_scalars_var(t: &testing::T) {
    let x = archsimd::load_uint64x4([0, 1, 2, 3])
    let y = archsimd::load_uint64x4([4, 5, 6, 7])
    let aa = select128_from_pair(x, 0, 0, y)
    let ab = select128_from_pair(x, 0, 1, y)
    let bc = select128_from_pair(x, 1, 2, y)
    let cd = select128_from_pair(x, 2, 3, y)
    let da = select128_from_pair(x, 3, 0, y)
    let dc = select128_from_pair(x, 3, 2, y)
    let r = ([uint64])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Uint64x4, mutable a: uint64, mutable b: uint64) {
        (a, b) = (2 * a, 2 * b)
        v.store(r)
        check_slices<uint64>(t, r, [a, a + 1, b, b + 1])
    }
    foo(aa, 0, 0)
    foo(ab, 0, 1)
    foo(bc, 1, 2)
    foo(cd, 2, 3)
    foo(da, 3, 0)
    foo(dc, 3, 2)
}

export function test_select2_from_pair_const(t: &testing::T) {
    let x = archsimd::load_uint64x2([0, 1])
    let y = archsimd::load_uint64x2([2, 3])
    let ll = x.concat_permute_scalars(0, 1, y)
    let hh = x.concat_permute_scalars(3, 2, y)
    let lh = x.concat_permute_scalars(0, 3, y)
    let hl = x.concat_permute_scalars(2, 1, y)
    let r = ([uint64])::with_length_and_capacity(2, 2)
    let foo = function(v: archsimd::Uint64x2, a: uint64, b: uint64) {
        v.store(r)
        check_slices<uint64>(t, r, [a, b])
    }
    foo(ll, 0, 1)
    foo(hh, 3, 2)
    foo(lh, 0, 3)
    foo(hl, 2, 1)
}

export function test_select2_from_pair_const_grouped_uint(t: &testing::T) {
    let x = archsimd::load_uint64x4([0, 1, 10, 11])
    let y = archsimd::load_uint64x4([2, 3, 12, 13])
    let ll = x.concat_permute_scalars_grouped(0, 1, y)
    let hh = x.concat_permute_scalars_grouped(3, 2, y)
    let lh = x.concat_permute_scalars_grouped(0, 3, y)
    let hl = x.concat_permute_scalars_grouped(2, 1, y)
    let r = ([uint64])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Uint64x4, a: uint64, b: uint64) {
        v.store(r)
        check_slices<uint64>(t, r, [a, b, a + 10, b + 10])
    }
    foo(ll, 0, 1)
    foo(hh, 3, 2)
    foo(lh, 0, 3)
    foo(hl, 2, 1)
}

export function test_select2_from_pair_const_grouped_float(t: &testing::T) {
    let x = archsimd::load_float64x4([0, 1, 10, 11])
    let y = archsimd::load_float64x4([2, 3, 12, 13])
    let ll = x.concat_permute_scalars_grouped(0, 1, y)
    let hh = x.concat_permute_scalars_grouped(3, 2, y)
    let lh = x.concat_permute_scalars_grouped(0, 3, y)
    let hl = x.concat_permute_scalars_grouped(2, 1, y)
    let r = ([float])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Float64x4, a: float, b: float) {
        v.store(r)
        check_slices<float>(t, r, [a, b, a + 10, b + 10])
    }
    foo(ll, 0, 1)
    foo(hh, 3, 2)
    foo(lh, 0, 3)
    foo(hl, 2, 1)
}

export function test_select2_from_pair_const_grouped_int(t: &testing::T) {
    let x = archsimd::load_int64x4([0, 1, 10, 11])
    let y = archsimd::load_int64x4([2, 3, 12, 13])
    let ll = x.concat_permute_scalars_grouped(0, 1, y)
    let hh = x.concat_permute_scalars_grouped(3, 2, y)
    let lh = x.concat_permute_scalars_grouped(0, 3, y)
    let hl = x.concat_permute_scalars_grouped(2, 1, y)
    let r = ([int64])::with_length_and_capacity(4, 4)
    let foo = function(v: archsimd::Int64x4, a: int64, b: int64) {
        v.store(r)
        check_slices<int64>(t, r, [a, b, a + 10, b + 10])
    }
    foo(ll, 0, 1)
    foo(hh, 3, 2)
    foo(lh, 0, 3)
    foo(hl, 2, 1)
}

export function test_select2_from_pair_const_grouped_int512(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let x = archsimd::load_int64x8([0, 1, 10, 11, 20, 21, 30, 31])
    let y = archsimd::load_int64x8([2, 3, 12, 13, 22, 23, 32, 33])
    let ll = x.concat_permute_scalars_grouped(0, 1, y)
    let hh = x.concat_permute_scalars_grouped(3, 2, y)
    let lh = x.concat_permute_scalars_grouped(0, 3, y)
    let hl = x.concat_permute_scalars_grouped(2, 1, y)
    let r = ([int64])::with_length_and_capacity(8, 8)
    let foo = function(v: archsimd::Int64x8, a: int64, b: int64) {
        v.store(r)
        check_slices<int64>(t, r, [a, b, a + 10, b + 10, a + 20, b + 20, a + 30, b + 30])
    }
    foo(ll, 0, 1)
    foo(hh, 3, 2)
    foo(lh, 0, 3)
    foo(hl, 2, 1)
}

export function test_string_amd64(mutable t: &testing::T) {
    let x = archsimd::load_uint32x4([0, 1, 2, 3])
    let y = archsimd::load_int64x4([-4, -5, -6, -7])
    let z = archsimd::load_float32x4([0.5, 1.5, -2.5, 3.5e9])
    let w = archsimd::load_float64x4([0.5, 1.5, -2.5, 3.5e9])
    let sx = "{0,1,2,3}"
    let sy = "{-4,-5,-6,-7}"
    let sz = "{0.5,1.5,-2.5,3.5e+09}"
    let sw = sz
    if x.string() != sx {
        t.common.errorf("x=%s wanted %s", x, sx)
    }
    if y.string() != sy {
        t.common.errorf("y=%s wanted %s", y, sy)
    }
    if z.string() != sz {
        t.common.errorf("z=%s wanted %s", z, sz)
    }
    if w.string() != sw {
        t.common.errorf("w=%s wanted %s", w, sw)
    }
    t.common.logf("w=%s", w)
    t.common.logf("x=%s", x)
    t.common.logf("y=%s", y)
    t.common.logf("z=%s", z)
}

export function test_mask_string(mutable t: &testing::T) {
    let x = archsimd::load_uint32x4([0, 1, 2, 3])
    let y: archsimd::Uint32x4 = any::zero()
    let m = x.equal(y)
    let w = "{1,0,0,0}"
    {
        let g = m.string()
        if g != w {
            t.common.errorf("got=%s wanted %s", g, w)
        }
    }
}

// a returns an slice of 16 int32
function a() -> [int32] {
    return ([int32])::with_length_and_capacity(16, 16)
}

// apply_to3 returns a 16-element slice of the results of
// applying f to the respective elements of vectors x, y, and z.
function apply_to3(x: archsimd::Int32x16, y: archsimd::Int32x16, z: archsimd::Int32x16, f: (int32, int32, int32) -> int32) -> [int32] {
    let ax = a()
    let ay = a()
    let az = a()
    x.store(ax)
    y.store(ay)
    z.store(az)
    let mutable r = a()
    for i in 0..<r.length() {
        r[i] = f(ax[i], ay[i], az[i])
    }
    return r
}

// apply_to4 returns a 16-element slice of the results of
// applying f to the respective elements of vectors x, y, z, and w.
function apply_to4(x: archsimd::Int32x16, y: archsimd::Int32x16, z: archsimd::Int32x16, w: archsimd::Int32x16, f: (int32, int32, int32, int32) -> int32) -> [int32] {
    let ax = a()
    let ay = a()
    let az = a()
    let aw = a()
    x.store(ax)
    y.store(ay)
    z.store(az)
    w.store(aw)
    let mutable r = ([int32])::with_length_and_capacity(ax.length(), ax.length())
    for i in 0..<r.length() {
        r[i] = f(ax[i], ay[i], az[i], aw[i])
    }
    return r
}

export function test_select_tern_opt_int32x16(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
        return
    }
    let ax: [int32] = [0, 1, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 1, 1, 1, 1]
    let ay: [int32] = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 1, 1, 1, 1]
    let az: [int32] = [0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0, 1]
    let aw: [int32] = [0, 1, 0, 1, 0, 0, 1, 1, 0, 0, 0, 0, 1, 1, 1, 1]
    let am: [int32] = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]
    let x = archsimd::load_int32x16(ax)
    let y = archsimd::load_int32x16(ay)
    let z = archsimd::load_int32x16(az)
    let w = archsimd::load_int32x16(aw)
    let m = archsimd::load_int32x16(am)
    let foo = function(v: archsimd::Int32x16, s: [int32]) {
        let r = ([int32])::with_length_and_capacity(16, 16)
        v.store(r)
        check_slices<int32>(t, r, s)
    }
    let t0 = w.xor(y).xor(z)
    let ft0 = function(w: int32, y: int32, z: int32) -> int32 {
        return w ^ y ^ z
    }
    foo(t0, apply_to3(w, y, z, ft0))
    let t1 = m.and(w.xor(y).xor(z.not()))
    let ft1 = function(m: int32, w: int32, y: int32, z: int32) -> int32 {
        return m & (w ^ y ^ ~z)
    }
    foo(t1, apply_to4(m, w, y, z, ft1))
    let t2 = x.xor(y).xor(z).and(x.xor(y).xor(z.not()))
    let ft2 = function(x: int32, y: int32, z: int32) -> int32 {
        return (x ^ y ^ z) & (x ^ y ^ ~z)
    }
    foo(t2, apply_to3(x, y, z, ft2))
}

export function test_masked_merge(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let x = archsimd::load_int64x4([1, 2, 3, 4])
    let y = archsimd::load_int64x4([5, 6, 1, 1])
    let z = archsimd::load_int64x4([-1, -2, -3, -4])
    let res = ([int64])::with_length(4)
    let expected: [int64] = [6, 8, -3, -4]
    let mask = x.less(y)
    if archsimd::x86.avx512() {
        x.add(y).merge(z, mask).store(res)
    } else {
        x.add(y).merge(z, mask).store(res)
    }
    for i in 0..<4 {
        if res[i] != expected[i] {
            t.common.errorf("got %d wanted %d", res[i], expected[i])
        }
    }
}

export function test_masked_if_else(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let x = archsimd::load_int64x4([1, 2, 3, 4])
    let y = archsimd::load_int64x4([5, 6, 1, 1])
    let z = archsimd::load_int64x4([-1, -2, -3, -4])
    let res = ([int64])::with_length(4)
    let expected: [int64] = [6, 8, -3, -4]
    let mask = x.less(y)
    if archsimd::x86.avx512() {
        x.add(y).if_else(mask, z).store(res)
    } else {
        x.add(y).if_else(mask, z).store(res)
    }
    for i in 0..<4 {
        if res[i] != expected[i] {
            t.common.errorf("got %d wanted %d", res[i], expected[i])
        }
    }
}

export function test_permute_scalars(t: &testing::T) {
    let x: [int32] = [11, 12, 13, 14]
    let want: [int32] = [12, 13, 14, 11]
    let got = ([int32])::with_length(4)
    archsimd::load_int32x4(x).permute_scalars(1, 2, 3, 0).store(got)
    check_slices(t, got, want)
}

export function test_permute_scalars_grouped(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let x: [int32] = [11, 12, 13, 14, 21, 22, 23, 24]
    let want: [int32] = [12, 13, 14, 11, 22, 23, 24, 21]
    let got = ([int32])::with_length(8)
    archsimd::load_int32x8(x).permute_scalars_grouped(1, 2, 3, 0).store(got)
    check_slices(t, got, want)
}

export function test_permute_scalars_hi(t: &testing::T) {
    let x: [int16] = [-1, -2, -3, -4, 11, 12, 13, 14]
    let want: [int16] = [-1, -2, -3, -4, 12, 13, 14, 11]
    let got = ([int16])::with_length(x.length())
    archsimd::load_int16x8(x).permute_scalars_hi(1, 2, 3, 0).store(got)
    check_slices(t, got, want)
}

export function test_permute_scalars_lo(t: &testing::T) {
    let x: [int16] = [11, 12, 13, 14, 4, 5, 6, 7]
    let want: [int16] = [12, 13, 14, 11, 4, 5, 6, 7]
    let got = ([int16])::with_length(x.length())
    archsimd::load_int16x8(x).permute_scalars_lo(1, 2, 3, 0).store(got)
    check_slices(t, got, want)
}

export function test_permute_scalars_hi_grouped(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let x: [int16] = [-1, -2, -3, -4, 11, 12, 13, 14, -11, -12, -13, -14, 111, 112, 113, 114]
    let want: [int16] = [-1, -2, -3, -4, 12, 13, 14, 11, -11, -12, -13, -14, 112, 113, 114, 111]
    let got = ([int16])::with_length(x.length())
    archsimd::load_int16x16(x).permute_scalars_hi_grouped(1, 2, 3, 0).store(got)
    check_slices(t, got, want)
}

export function test_permute_scalars_lo_grouped(mutable t: &testing::T) {
    if not archsimd::x86.avx2() {
        t.common.skip("Test requires X86.AVX2, not available on this hardware")
        return
    }
    let x: [int16] = [11, 12, 13, 14, 4, 5, 6, 7, 111, 112, 113, 114, 14, 15, 16, 17]
    let want: [int16] = [12, 13, 14, 11, 4, 5, 6, 7, 112, 113, 114, 111, 14, 15, 16, 17]
    let got = ([int16])::with_length(x.length())
    archsimd::load_int16x16(x).permute_scalars_lo_grouped(1, 2, 3, 0).store(got)
    check_slices(t, got, want)
}

export function test_cl_mul(t: &testing::T) {
    let x = archsimd::load_uint64x2([1, 5])
    let y = archsimd::load_uint64x2([3, 9])
    let foo = function(v: archsimd::Uint64x2, s: [uint64]) {
        let r = ([uint64])::with_length_and_capacity(2, 2)
        v.store(r)
        check_slices<uint64>(t, r, s)
    }
    foo(x.carryless_multiply_even(y), [3, 0])
    foo(x.carryless_multiply_even_odd(y), [9, 0])
    foo(x.carryless_multiply_odd_even(y), [15, 0])
    foo(x.carryless_multiply_odd(y), [45, 0])
    foo(y.carryless_multiply_even(y), [5, 0])
}

function add_pairs_slice<T: Number>(a: [T], b: [T]) -> [T] {
    let mutable r = ([T])::with_length(a.length())
    for i in 0..<a.length() / 2 {
        r[i] = a[2 * i] + a[2 * i + 1]
        r[i + a.length() / 2] = b[2 * i] + b[2 * i + 1]
    }
    return r
}

function sub_pairs_slice<T: Number>(a: [T], b: [T]) -> [T] {
    let mutable r = ([T])::with_length(a.length())
    for i in 0..<a.length() / 2 {
        r[i] = a[2 * i] - a[2 * i + 1]
        r[i + a.length() / 2] = b[2 * i] - b[2 * i + 1]
    }
    return r
}

function add_pairs_grouped_slice<T: Number>(a: [T], b: [T]) -> [T] {
    let group = (128 / unsafe::sizeof(a[0])) as integer
    let mutable r = ([T])::with_capacity(a.length())
    for i in 0..<a.length() / group {
        r = r.extend(add_pairs_slice(a[i * group..<(i + 1) * group], b[i * group..<(i + 1) * group]))
    }
    return r
}

function sub_pairs_grouped_slice<T: Number>(a: [T], b: [T]) -> [T] {
    let group = (128 / unsafe::sizeof(a[0])) as integer
    let mutable r = ([T])::with_capacity(a.length())
    for i in 0..<a.length() / group {
        r = r.extend(sub_pairs_slice(a[i * group..<(i + 1) * group], b[i * group..<(i + 1) * group]))
    }
    return r
}

export function test_add_sub_pairs(t: &testing::T) {
    test_int16x8_binary(t, archsimd::int16x8.concat_add_pairs, add_pairs_slice<int16>)
    test_int16x8_binary(t, archsimd::int16x8.concat_sub_pairs, sub_pairs_slice<int16>)
    test_uint16x8_binary(t, archsimd::uint16x8.concat_add_pairs, add_pairs_slice<uint16>)
    test_uint16x8_binary(t, archsimd::uint16x8.concat_sub_pairs, sub_pairs_slice<uint16>)
    test_int32x4_binary(t, archsimd::int32x4.concat_add_pairs, add_pairs_slice<int32>)
    test_int32x4_binary(t, archsimd::int32x4.concat_sub_pairs, sub_pairs_slice<int32>)
    test_uint32x4_binary(t, archsimd::uint32x4.concat_add_pairs, add_pairs_slice<uint32>)
    test_uint32x4_binary(t, archsimd::uint32x4.concat_sub_pairs, sub_pairs_slice<uint32>)
    test_float32x4_binary(t, archsimd::float32x4.concat_add_pairs, add_pairs_slice<float32>)
    test_float32x4_binary(t, archsimd::float32x4.concat_sub_pairs, sub_pairs_slice<float32>)
    test_float64x2_binary(t, archsimd::float64x2.concat_add_pairs, add_pairs_slice<float>)
    test_float64x2_binary(t, archsimd::float64x2.concat_sub_pairs, sub_pairs_slice<float>)
    if archsimd::x86.avx2() {
        test_int16x16_binary(t, archsimd::int16x16.concat_add_pairs_grouped, add_pairs_grouped_slice<int16>)
        test_int16x16_binary(t, archsimd::int16x16.concat_sub_pairs_grouped, sub_pairs_grouped_slice<int16>)
        test_uint16x16_binary(t, archsimd::uint16x16.concat_add_pairs_grouped, add_pairs_grouped_slice<uint16>)
        test_uint16x16_binary(t, archsimd::uint16x16.concat_sub_pairs_grouped, sub_pairs_grouped_slice<uint16>)
        test_int32x8_binary(t, archsimd::int32x8.concat_add_pairs_grouped, add_pairs_grouped_slice<int32>)
        test_int32x8_binary(t, archsimd::int32x8.concat_sub_pairs_grouped, sub_pairs_grouped_slice<int32>)
        test_uint32x8_binary(t, archsimd::uint32x8.concat_add_pairs_grouped, add_pairs_grouped_slice<uint32>)
        test_uint32x8_binary(t, archsimd::uint32x8.concat_sub_pairs_grouped, sub_pairs_grouped_slice<uint32>)
        test_float32x8_binary(t, archsimd::float32x8.concat_add_pairs_grouped, add_pairs_grouped_slice<float32>)
        test_float32x8_binary(t, archsimd::float32x8.concat_sub_pairs_grouped, sub_pairs_grouped_slice<float32>)
        test_float64x4_binary(t, archsimd::float64x4.concat_add_pairs_grouped, add_pairs_grouped_slice<float>)
        test_float64x4_binary(t, archsimd::float64x4.concat_sub_pairs_grouped, sub_pairs_grouped_slice<float>)
    }
}

function conv_concat_slice<T: Number, U: Number>(a: [T], b: [T], conv: (T) -> U) -> [U] {
    let mutable r = ([U])::with_length(a.length() + b.length())
    for (i, v) in a {
        r[i] = conv(v)
    }
    for (i, v) in b {
        r[a.length() + i] = conv(v)
    }
    return r
}

function conv_concat_grouped_slice<T: Number, U: Number>(a: [T], b: [T], conv: (T) -> U) -> [U] {
    let group = (128 / unsafe::sizeof(a[0])) as integer
    let mutable r = ([U])::with_capacity(a.length() + b.length())
    {
        let mutable i = 0
        while i < a.length() / group {
            r = r.extend(conv_concat_slice(a[i * group..<(i + 1) * group], b[i * group..<(i + 1) * group], conv))
            i += 1
        }
    }
    return r
}

export function test_saturate_concat(mutable t: &testing::T) {
    for_slice_pair(t, int32s, 4, function(x: [int32], y: [int32]) -> boolean {
        let a = archsimd::load_int32x4(x)
        let b = archsimd::load_int32x4(y)
        let mutable out: [int16; 8] = ([int16; 8])::zero()
        a.saturate_to_int16_concat(b).store_array(&out)
        let want = conv_concat_slice(x, y, sat_to_int16)
        return check_slices_log_input(t, out[..], want, 0, function() {
            t.common.logf("x=%v, y=%v", x, y)
        })
    })
    for_slice_pair(t, int32s, 4, function(x: [int32], y: [int32]) -> boolean {
        let a = archsimd::load_int32x4(x)
        let b = archsimd::load_int32x4(y)
        let mutable out: [uint16; 8] = ([uint16; 8])::zero()
        a.saturate_to_uint16_concat(b).store_array(&out)
        let want = conv_concat_slice(x, y, sat_to_uint16)
        return check_slices_log_input(t, out[..], want, 0, function() {
            t.common.logf("x=%v, y=%v", x, y)
        })
    })
    if archsimd::x86.avx2() {
        for_slice_pair(t, int32s, 8, function(x: [int32], y: [int32]) -> boolean {
            let a = archsimd::load_int32x8(x)
            let b = archsimd::load_int32x8(y)
            let mutable out: [int16; 16] = ([int16; 16])::zero()
            a.saturate_to_int16_concat_grouped(b).store_array(&out)
            let want = conv_concat_grouped_slice(x, y, sat_to_int16)
            return check_slices_log_input(t, out[..], want, 0, function() {
                t.common.logf("x=%v, y=%v", x, y)
            })
        })
        for_slice_pair(t, int32s, 8, function(x: [int32], y: [int32]) -> boolean {
            let a = archsimd::load_int32x8(x)
            let b = archsimd::load_int32x8(y)
            let mutable out: [uint16; 16] = ([uint16; 16])::zero()
            a.saturate_to_uint16_concat_grouped(b).store_array(&out)
            let want = conv_concat_grouped_slice(x, y, sat_to_uint16)
            return check_slices_log_input(t, out[..], want, 0, function() {
                t.common.logf("x=%v, y=%v", x, y)
            })
        })
    }
    if archsimd::x86.avx512() {
        for_slice_pair(t, int32s, 16, function(x: [int32], y: [int32]) -> boolean {
            let a = archsimd::load_int32x16(x)
            let b = archsimd::load_int32x16(y)
            let mutable out: [int16; 32] = ([int16; 32])::zero()
            a.saturate_to_int16_concat_grouped(b).store_array(&out)
            let want = conv_concat_grouped_slice(x, y, sat_to_int16)
            return check_slices_log_input(t, out[..], want, 0, function() {
                t.common.logf("x=%v, y=%v", x, y)
            })
        })
        for_slice_pair(t, int32s, 16, function(x: [int32], y: [int32]) -> boolean {
            let a = archsimd::load_int32x16(x)
            let b = archsimd::load_int32x16(y)
            let mutable out: [uint16; 32] = ([uint16; 32])::zero()
            a.saturate_to_uint16_concat_grouped(b).store_array(&out)
            let want = conv_concat_grouped_slice(x, y, sat_to_uint16)
            return check_slices_log_input(t, out[..], want, 0, function() {
                t.common.logf("x=%v, y=%v", x, y)
            })
        })
    }
}

function test_mask_or8x64(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int8])::with_length(64)
    let want: [int8] = [
        -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, -1, 0, 0, 0, -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0,
        -1, 0, 0, -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, -1, 0, -1, 0, 0, 0, 0, 0, 0, 0, -1,
        0, 0, 0, 0, 0, 0, -1
    ]
    let a: archsimd::Int8x64 = any::zero()
    let b = archsimd::load_int8x64(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int8x64()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or16x32(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int16])::with_length(32)
    let want: [int16] = [
        -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, -1, 0, -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0,
        0, 0, -1
    ]
    let a: archsimd::Int16x32 = any::zero()
    let b = archsimd::load_int16x32(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int16x32()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or32x16(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int32])::with_length(16)
    let want: [int32] = [-1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, 0, -1]
    let a: archsimd::Int32x16 = any::zero()
    let b = archsimd::load_int32x16(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int32x16()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or64x8(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int64])::with_length(8)
    let want: [int64] = [-1, 0, 0, 0, 0, 0, -1, -1]
    let a: archsimd::Int64x8 = any::zero()
    let b = archsimd::load_int64x8(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int64x8()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or8x32(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int8])::with_length(32)
    let want: [int8] = [
        -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, -1, 0, -1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0,
        0, 0, -1
    ]
    let a: archsimd::Int8x32 = any::zero()
    let b = archsimd::load_int8x32(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int8x32()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or16x16(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int16])::with_length(16)
    let want: [int16] = [-1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, -1, -1]
    let a: archsimd::Int16x16 = any::zero()
    let b = archsimd::load_int16x16(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int16x16()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or32x8(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int32])::with_length(8)
    let want: [int32] = [-1, 0, 0, 0, 0, 0, -1, -1]
    let a: archsimd::Int32x8 = any::zero()
    let b = archsimd::load_int32x8(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int32x8()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or64x4(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int64])::with_length(4)
    let want: [int64] = [-1, 0, 0, -1]
    let a: archsimd::Int64x4 = any::zero()
    let b = archsimd::load_int64x4(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int64x4()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or8x16(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int8])::with_length(16)
    let want: [int8] = [-1, 0, 0, 0, 0, 0, 0, 0, -1, 0, 0, 0, 0, 0, -1, -1]
    let a: archsimd::Int8x16 = any::zero()
    let b = archsimd::load_int8x16(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int8x16()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or16x8(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int16])::with_length(8)
    let want: [int16] = [-1, 0, 0, 0, 0, 0, -1, -1]
    let a: archsimd::Int16x8 = any::zero()
    let b = archsimd::load_int16x8(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int16x8()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or32x4(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int32])::with_length(4)
    let want: [int32] = [-1, 0, 0, -1]
    let a: archsimd::Int32x4 = any::zero()
    let b = archsimd::load_int32x4(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int32x4()
    c.store(s)
    check_slices(t, s, want)
}

function test_mask_or64x2(t: &testing::T) {
    if not archsimd::x86.avx512() {
        return
    }
    let s = ([int64])::with_length(2)
    let want: [int64] = [-1, 0]
    let a: archsimd::Int64x2 = any::zero()
    let b = archsimd::load_int64x2(want)
    let m1 = a.less(a)
    let m2 = b.less(a)
    let m3 = m1.or(m2)
    let c = m3.to_int64x2()
    c.store(s)
    check_slices(t, s, want)
}

export function test_mask_or(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.common.skip("Test requires X86.AVX512, not available on this hardware")
    }
    test_mask_or8x64(t)
    test_mask_or16x32(t)
    test_mask_or32x16(t)
    test_mask_or64x8(t)
    test_mask_or8x32(t)
    test_mask_or16x16(t)
    test_mask_or32x8(t)
    test_mask_or64x4(t)
    test_mask_or8x16(t)
    test_mask_or16x8(t)
    test_mask_or32x4(t)
    test_mask_or64x2(t)
}
