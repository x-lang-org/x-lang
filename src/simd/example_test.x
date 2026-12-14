// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/example_test.go
module simd_test

import fmt
import simd
import unsafe as _

//go:linkname example_int8s_add simd.ExampleInt8s_Add
export function example_int8s_add() {
    let in1: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0
    ]
    let in2: [int8] = [
        10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 100, 10, 10, 10, 16, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    ]
    let v1 = simd::load_int8s(in1)
    let v2 = simd::load_int8s(in2)
    let sum = v1.add(v2)
    let out = ([int8])::with_length(sum.len())
    sum.store(out)
    fmt::println(out[..<16])
}

//go:linkname example_int8s_masked simd.ExampleInt8s_Masked
export function example_int8s_masked() {
    let v1 = simd::load_int8s([
        1, -2, 3, -4, 5, -6, 7, -8, 9, -10, 11, -12, 13, -14, 15, -16, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0
    ])
    let v2 = simd::Int8s {}
    let mask = v1.greater(v2)
    let res = v1.masked(mask)
    let out = ([int8])::with_length(res.len())
    res.store(out)
    fmt::println(out[..<16])
}

//go:linkname example_load_int8s_part simd.ExampleLoadInt8sPart
export function example_load_int8s_part() {
    let s: [int8] = [1, 2, 3, 4, 5]
    let (v, n) = simd::load_int8s_part(s)
    fmt::printf("Loaded %d elements\n", n)
    let out = ([int8])::with_length(n)
    v.store_part(out)
    fmt::println(out)
}

//go:linkname example_float32s_mul_add simd.ExampleFloat32s_MulAdd
export function example_float32s_mul_add() {
    let v1 = simd::load_float32s([1.5, 2.5, 3.5, 4.5, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    let v2 = simd::load_float32s([2.0, 2.0, 2.0, 2.0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    let v3 = simd::load_float32s([1.0, 2.0, 3.0, 4.0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
    let res = v1.mul_add(v2, v3)
    let out = ([float32])::with_length(res.len())
    res.store(out)
    fmt::println(out[..<4])
}

//go:linkname example_int16s_shift_all_left simd.ExampleInt16s_ShiftAllLeft
export function example_int16s_shift_all_left() {
    let in: [int16] = [
        1, 2, 4, 8, 16, 32, 64, 128, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0
    ]
    let v = simd::load_int16s(in)
    let res = v.shift_all_left(2)
    let out = ([int16])::with_length(res.len())
    res.store(out)
    fmt::println(out[..<8])
}

//go:linkname example_int16s_rotate_all_left simd.ExampleInt16s_RotateAllLeft
export function example_int16s_rotate_all_left() {
    let in: [int16] = [
        0x00f0, 0x1234, 0, 0, 0, 0, 0, 0x7000, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0
    ]
    let v = simd::load_int16s(in)
    let res = v.rotate_all_left(4)
    let out = ([int16])::with_length(res.len())
    res.store(out)
    fmt::printf("%#04x\n", out[..<8])
}
