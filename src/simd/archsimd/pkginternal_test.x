// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/pkginternal_test.go
module archsimd_test

import fmt
import os
import simd.archsimd
import simd.archsimd.internal.test_helpers
import testing
import unsafe as _

//go:linkname test_main simd/archsimd.TestMain
export function test_main(mutable m: &testing::M) {
    if not archsimd::x86.avx() {
        fmt::fprintln(os::stderr, "Skipping tests: AVX is not available")
        os::exit(0)
    }
    os::exit(m.run())
}

//go:linkname test_concat_selected_constant64 simd/archsimd.TestConcatSelectedConstant64
export function test_concat_selected_constant64(t: &testing::T) {
    let a = ([int64])::with_length(2)
    let x = archsimd::load_int64x2([4, 5])
    let y = archsimd::load_int64x2([6, 7])
    let z = x.export_test_concat_selected_constant(0b10, y)
    z.store(a)
    test_helpers::check_slices<int64>(t, a, [4, 7])
}

//go:linkname test_concat_selected_constant_grouped64 simd/archsimd.TestConcatSelectedConstantGrouped64
export function test_concat_selected_constant_grouped64(t: &testing::T) {
    let a = ([float])::with_length(4)
    let x = archsimd::load_float64x4([4, 5, 8, 9])
    let y = archsimd::load_float64x4([6, 7, 10, 11])
    let z = x.export_test_concat_selected_constant_grouped(0b_11_10, y)
    z.store(a)
    test_helpers::check_slices<float>(t, a, [4, 7, 9, 11])
}

//go:linkname test_concat_selected_constant32 simd/archsimd.TestConcatSelectedConstant32
export function test_concat_selected_constant32(t: &testing::T) {
    let a = ([float32])::with_length(4)
    let x = archsimd::load_float32x4([4, 5, 8, 9])
    let y = archsimd::load_float32x4([6, 7, 10, 11])
    let z = x.export_test_concat_selected_constant(0b_11_01_10_00, y)
    z.store(a)
    test_helpers::check_slices<float32>(t, a, [4, 8, 7, 11])
}

//go:linkname test_concat_selected_constant_grouped32 simd/archsimd.TestConcatSelectedConstantGrouped32
export function test_concat_selected_constant_grouped32(t: &testing::T) {
    let a = ([uint32])::with_length(8)
    let x = archsimd::load_uint32x8([0, 1, 2, 3, 8, 9, 10, 11])
    let y = archsimd::load_uint32x8([4, 5, 6, 7, 12, 13, 14, 15])
    let z = x.export_test_concat_selected_constant_grouped(0b_11_01_00_10, y)
    z.store(a)
    test_helpers::check_slices<uint32>(t, a, [2, 0, 5, 7, 10, 8, 13, 15])
}

//go:linkname test_tern simd/archsimd.TestTern
export function test_tern(mutable t: &testing::T) {
    if not archsimd::x86.avx512() {
        t.skip("This test needs AVX512")
    }
    let x = archsimd::load_int32x8([0, 0, 0, 0, 1, 1, 1, 1])
    let y = archsimd::load_int32x8([0, 0, 1, 1, 0, 0, 1, 1])
    let z = archsimd::load_int32x8([0, 1, 0, 1, 0, 1, 0, 1])
    let foo = function(w: archsimd::Int32x8, k: uint8) {
        let a = ([int32])::with_length(8)
        w.store(a)
        t.logf("For k=%0b, w=%v", k, a)
        for (i, b) in a {
            if ((k as int32) >> i) & 1 != b {
                t.errorf("Element %d of stored slice (=%d) did not match corresponding bit in 0b%b", i, b, k)
            }
        }
    }
    foo(x.export_test_tern(0b1111_0000, y, z), 0b1111_0000)
    foo(x.export_test_tern(0b1100_1100, y, z), 0b1100_1100)
    foo(x.export_test_tern(0b1010_1010, y, z), 0b1010_1010)
}

//go:linkname test_select2x4x32 simd/archsimd.TestSelect2x4x32
export function test_select2x4x32(mutable t: &testing::T) {
    {
        let mutable a: byte = 0
        while a < 8 as uint8 {
            {
                let mutable b: byte = 0
                while b < 8 as uint8 {
                    {
                        let mutable c: byte = 0
                        while c < 8 as uint8 {
                            {
                                let mutable d: byte = 0
                                while d < 8 as uint8 {
                                    let x = archsimd::load_int32x4([0, 1, 2, 3])
                                    let y = archsimd::load_int32x4([4, 5, 6, 7])
                                    let z = select2x4x32(x, a, b, c, d, y)
                                    let w = ([int32])::with_length_and_capacity(4, 4)
                                    z.store(w)
                                    if w[0] != a as int32 or w[1] != b as int32 or w[2] != c as int32 or w[3] != d as int32 {
                                        t.errorf("Expected [%d %d %d %d] got %v", a, b, c, d, w)
                                    }
                                    d += 1
                                }
                            }
                            c += 1
                        }
                    }
                    b += 1
                }
            }
            a += 1
        }
    }
}

//go:linkname test_select2x8x32_grouped simd/archsimd.TestSelect2x8x32Grouped
export function test_select2x8x32_grouped(mutable t: &testing::T) {
    {
        let mutable a: byte = 0
        while a < 8 as uint8 {
            {
                let mutable b: byte = 0
                while b < 8 as uint8 {
                    {
                        let mutable c: byte = 0
                        while c < 8 as uint8 {
                            {
                                let mutable d: byte = 0
                                while d < 8 as uint8 {
                                    let x = archsimd::load_int32x8([0, 1, 2, 3, 10, 11, 12, 13])
                                    let y = archsimd::load_int32x8([4, 5, 6, 7, 14, 15, 16, 17])
                                    let z = select2x8x32_grouped(x, a, b, c, d, y)
                                    let w = ([int32])::with_length_and_capacity(8, 8)
                                    z.store(w)
                                    if w[0] != a as int32 or w[1] != b as int32 or w[2] != c as int32 or w[3] != d as int32 or w[4] != (10 + a) as int32 or w[5] != (10 + b) as int32 or w[6] != (10 + c) as int32 or w[7] != (10 + d) as int32 {
                                        t.errorf("Expected [%d %d %d %d %d %d %d %d] got %v", a, b, c, d, 10 + a, 10 + b, 10 + c, 10 + d, w)
                                    }
                                    d += 1
                                }
                            }
                            c += 1
                        }
                    }
                    b += 1
                }
            }
            a += 1
        }
    }
}

// select2x4x32 returns a selection of 4 elements in x and y, numbered
// 0-7, where 0-3 are the four elements of x and 4-7 are the four elements
// of y.
function select2x4x32(x: archsimd::Int32x4, mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: archsimd::Int32x4) -> archsimd::Int32x4 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        archsimd::llll => {
            return x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, c, d), x)
        }
        archsimd::hhhh => {
            return y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, c, d), y)
        }
        archsimd::llhh => {
            return x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, c, d), y)
        }
        archsimd::hhll => {
            return y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, c, d), x)
        }
        archsimd::hlll => {
            let z = y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, a, b, b), x)
            return z.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(0, 2, c, d), x)
        }
        archsimd::lhll => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, a, b, b), y)
            return z.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(0, 2, c, d), x)
        }
        archsimd::hlhh => {
            let z = y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, a, b, b), x)
            return z.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(0, 2, c, d), y)
        }
        archsimd::lhhh => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, a, b, b), y)
            return z.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(0, 2, c, d), y)
        }
        archsimd::lllh => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(c, c, d, d), y)
            return x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::llhl => {
            let z = y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(c, c, d, d), x)
            return x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::hhlh => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(c, c, d, d), y)
            return y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::hhhl => {
            let z = y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(c, c, d, d), x)
            return y.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::lhlh => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, c, b, d), y)
            return z.export_test_concat_selected_constant(0b11_01_10_00, z)
        }
        archsimd::hlhl => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(b, d, a, c), y)
            return z.export_test_concat_selected_constant(0b01_11_00_10, z)
        }
        archsimd::hllh => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(b, c, a, d), y)
            return z.export_test_concat_selected_constant(0b11_01_00_10, z)
        }
        archsimd::lhhl => {
            let z = x.export_test_concat_selected_constant(archsimd::export_test_csc_imm4(a, d, b, c), y)
            return z.export_test_concat_selected_constant(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}

//go:linkname select2x8x32_grouped simd/archsimd.select2x8x32Grouped
function select2x8x32_grouped(x: archsimd::Int32x8, mutable a: uint8, mutable b: uint8, mutable c: uint8, mutable d: uint8, y: archsimd::Int32x8) -> archsimd::Int32x8 {
    let pattern = (a >> 2) + ((b & 4) >> 1) + (c & 4) + ((d & 4) << 1)
    (a, b, c, d) = (a & 3, b & 3, c & 3, d & 3)
    when pattern is {
        archsimd::llll => {
            return x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, c, d), x)
        }
        archsimd::hhhh => {
            return y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, c, d), y)
        }
        archsimd::llhh => {
            return x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, c, d), y)
        }
        archsimd::hhll => {
            return y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, c, d), x)
        }
        archsimd::hlll => {
            let z = y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, a, b, b), x)
            return z.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(0, 2, c, d), x)
        }
        archsimd::lhll => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, a, b, b), y)
            return z.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(0, 2, c, d), x)
        }
        archsimd::hlhh => {
            let z = y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, a, b, b), x)
            return z.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(0, 2, c, d), y)
        }
        archsimd::lhhh => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, a, b, b), y)
            return z.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(0, 2, c, d), y)
        }
        archsimd::lllh => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(c, c, d, d), y)
            return x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::llhl => {
            let z = y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(c, c, d, d), x)
            return x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::hhlh => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(c, c, d, d), y)
            return y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::hhhl => {
            let z = y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(c, c, d, d), x)
            return y.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, b, 0, 2), z)
        }
        archsimd::lhlh => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, c, b, d), y)
            return z.export_test_concat_selected_constant_grouped(0b11_01_10_00, z)
        }
        archsimd::hlhl => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(b, d, a, c), y)
            return z.export_test_concat_selected_constant_grouped(0b01_11_00_10, z)
        }
        archsimd::hllh => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(b, c, a, d), y)
            return z.export_test_concat_selected_constant_grouped(0b11_01_00_10, z)
        }
        archsimd::lhhl => {
            let z = x.export_test_concat_selected_constant_grouped(archsimd::export_test_csc_imm4(a, d, b, c), y)
            return z.export_test_concat_selected_constant_grouped(0b01_11_10_00, z)
        }
    }
    panic("missing case, switch should be exhaustive")
}
