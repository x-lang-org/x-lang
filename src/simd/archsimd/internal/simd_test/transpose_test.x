// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/transpose_test.go
module simd_test

import fmt
import simd.archsimd
import testing

export function transpose4(a0: archsimd::Int32x4, a1: archsimd::Int32x4, a2: archsimd::Int32x4, a3: archsimd::Int32x4) -> (archsimd::Int32x4, archsimd::Int32x4, archsimd::Int32x4, archsimd::Int32x4) {
    let mutable b0: archsimd::Int32x4 = any::zero()
    let mutable b1: archsimd::Int32x4 = any::zero()
    let mutable b2: archsimd::Int32x4 = any::zero()
    let mutable b3: archsimd::Int32x4 = any::zero()
    let t0 = a0.interleave_lo(a1)
    let t1 = a0.interleave_hi(a1)
    let t2 = a2.interleave_lo(a3)
    let t3 = a2.interleave_hi(a3)
    b0 = t0.concat_permute_scalars(0, 1, 4, 5, t2)
    b1 = t0.concat_permute_scalars(2, 3, 6, 7, t2)
    b2 = t1.concat_permute_scalars(0, 1, 4, 5, t3)
    b3 = t1.concat_permute_scalars(2, 3, 6, 7, t3)
    return (b0, b1, b2, b3)
}

export function transpose8(mutable a0: archsimd::Int32x8, mutable a1: archsimd::Int32x8, mutable a2: archsimd::Int32x8, mutable a3: archsimd::Int32x8, mutable a4: archsimd::Int32x8, mutable a5: archsimd::Int32x8, mutable a6: archsimd::Int32x8, mutable a7: archsimd::Int32x8) -> (archsimd::Int32x8, archsimd::Int32x8, archsimd::Int32x8, archsimd::Int32x8, archsimd::Int32x8, archsimd::Int32x8, archsimd::Int32x8, archsimd::Int32x8) {
    let mutable b0: archsimd::Int32x8 = any::zero()
    let mutable b1: archsimd::Int32x8 = any::zero()
    let mutable b2: archsimd::Int32x8 = any::zero()
    let mutable b3: archsimd::Int32x8 = any::zero()
    let mutable b4: archsimd::Int32x8 = any::zero()
    let mutable b5: archsimd::Int32x8 = any::zero()
    let mutable b6: archsimd::Int32x8 = any::zero()
    let mutable b7: archsimd::Int32x8 = any::zero()
    let t0 = a0.interleave_lo_grouped(a1)
    let t1 = a0.interleave_hi_grouped(a1)
    let t2 = a2.interleave_lo_grouped(a3)
    let t3 = a2.interleave_hi_grouped(a3)
    let t4 = a4.interleave_lo_grouped(a5)
    let t5 = a4.interleave_hi_grouped(a5)
    let t6 = a6.interleave_lo_grouped(a7)
    let t7 = a6.interleave_hi_grouped(a7)
    a0 = t0.concat_permute_scalars_grouped(0, 1, 4, 5, t2)
    a1 = t0.concat_permute_scalars_grouped(2, 3, 6, 7, t2)
    a2 = t1.concat_permute_scalars_grouped(0, 1, 4, 5, t3)
    a3 = t1.concat_permute_scalars_grouped(2, 3, 6, 7, t3)
    a4 = t4.concat_permute_scalars_grouped(0, 1, 4, 5, t6)
    a5 = t4.concat_permute_scalars_grouped(2, 3, 6, 7, t6)
    a6 = t5.concat_permute_scalars_grouped(0, 1, 4, 5, t7)
    a7 = t5.concat_permute_scalars_grouped(2, 3, 6, 7, t7)
    b0 = a0.concat_permute128_scalars(0, 2, a4)
    b4 = a0.concat_permute128_scalars(1, 3, a4)
    b1 = a1.concat_permute128_scalars(0, 2, a5)
    b5 = a1.concat_permute128_scalars(1, 3, a5)
    b2 = a2.concat_permute128_scalars(0, 2, a6)
    b6 = a2.concat_permute128_scalars(1, 3, a6)
    b3 = a3.concat_permute128_scalars(0, 2, a7)
    b7 = a3.concat_permute128_scalars(1, 3, a7)
    return (b0, b1, b2, b3, b4, b5, b6, b7)
}

export function test_transpose4(t: &testing::T) {
    let r = ([int32])::with_length_and_capacity(16, 16)
    let w = archsimd::load_int32x4([0xA, 0xB, 0xC, 0xD])
    let x = archsimd::load_int32x4([1, 2, 3, 4])
    let y = archsimd::load_int32x4([0xE, 0xF, 0x10, 0x11])
    let z = archsimd::load_int32x4([5, 6, 7, 8])
    let (a, b, c, d) = transpose4(w, x, y, z)
    a.store(r[0..])
    b.store(r[4..])
    c.store(r[8..])
    d.store(r[12..])
    check_slices<int32>(t, r, [0xA, 1, 0xE, 5, 0xB, 2, 0xF, 6, 0xC, 3, 0x10, 7, 0xD, 4, 0x11, 8])
}

export function test_transpose8(t: &testing::T) {
    let m = ([int32])::with_length(8)
    let mutable a = []
    {
        let mutable i = 1 as int32
        while i <= 64 {
            a = a.appending(i)
            i += 1
        }
    }
    let mutable p = archsimd::load_int32x8(a[0..])
    let mutable q = archsimd::load_int32x8(a[8..])
    let mutable r = archsimd::load_int32x8(a[16..])
    let mutable s = archsimd::load_int32x8(a[24..])
    let mutable w = archsimd::load_int32x8(a[32..])
    let mutable x = archsimd::load_int32x8(a[40..])
    let mutable y = archsimd::load_int32x8(a[48..])
    let mutable z = archsimd::load_int32x8(a[56..])
    (p, q, r, s, w, x, y, z) = transpose8(p, q, r, s, w, x, y, z)
    let foo = function(a: archsimd::Int32x8, z: int32) {
        a.store(m)
        let mutable o: [int32] = nil
        {
            let mutable i = 0 as int32
            while i < 8 {
                o = o.appending(z + i * 8)
                i += 1
            }
        }
        check_slices<int32>(t, m, o)
    }
    foo(p, 1)
    foo(q, 2)
    foo(r, 3)
    foo(s, 4)
    foo(w, 5)
    foo(x, 6)
    foo(y, 7)
    foo(z, 8)
}

export const BIG = 20000

let mutable big_matrix: [[int32]] = nil

// 9x9 is smallest matrix with diagonal and off-diagonal tiles, plus a fringe.
let mutable nine_matrix: [[int32]] = nil

let mutable thirty_matrix: [[int32]] = nil

function fill(mutable m: [[int32]]) {
    for i in 0..<m.length() {
        m[i] = ([int32])::with_length(m.length())
        for j in 0..<m[i].length() {
            m[i][j] = ((-i << 16) + j) as int32
        }
    }
}

function is_transposed(m: [[int32]]) -> boolean {
    for (i, mi) in m {
        for (j, a) in mi {
            if a != ((-j << 16) + i) as int32 {
                return false
            }
        }
    }
    return true
}

function dupe(m: [[int32]]) -> [[int32]] {
    let n = m.length()
    let mutable p = ([[int32]])::with_length_and_capacity(n, n)
    for i in 0..<p.length() {
        let mutable t = ([int32])::with_length(n)
        for (j, a) in m[i] {
            t[j] = a
        }
        p[i] = t
    }
    return p
}

function init() {
    big_matrix = ([[int32]])::with_length_and_capacity(BIG, BIG)
    fill(big_matrix)
    nine_matrix = ([[int32]])::with_length_and_capacity(9, 9)
    fill(nine_matrix)
    thirty_matrix = ([[int32]])::with_length_and_capacity(30, 30)
    fill(thirty_matrix)
}

export function benchmark_plain_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose_plain(d)
    }
}

export function benchmark_tiled4_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose_tiled4(d)
    }
}

export function benchmark_tiled8_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose_tiled8(d)
    }
}

export function benchmark2_blocked_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose2_blocked(d)
    }
}

export function benchmark3_blocked_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose3_blocked(d)
    }
}

export function benchmark4_blocked_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose4_blocked(d)
    }
}

export function benchmark5a_blocked_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose5a_blocked(d)
    }
}

export function benchmark5b_blocked_transpose(mutable b: &testing::B) {
    let d = dupe(big_matrix)
    while b.loop() {
        transpose5b_blocked(d)
    }
}

function transpose_plain(mutable m: [[int32]]) {
    for i in 0..<m.length() {
        {
            let mutable j = 0
            while j < i {
                let t = m[i][j]
                m[i][j] = m[j][i]
                m[j][i] = t
                j += 1
            }
        }
    }
}

export function test_transpose_plain(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    t.common.logf("Input matrix is %s", format_matrix(d))
    transpose_plain(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %s", format_matrix(d))
    } else {
        t.common.logf("Transposed plain matrix = %s", format_matrix(d))
    }
}

export function test_transpose2_blocked(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    t.common.logf("Input matrix is %s", format_matrix(d))
    transpose2_blocked(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %s", format_matrix(d))
    }
}

export function test_transpose3_blocked(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    t.common.logf("Input matrix is %s", format_matrix(d))
    transpose3_blocked(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %s", format_matrix(d))
    }
}

export function test_transpose4_blocked(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    t.common.logf("Input matrix is %s", format_matrix(d))
    transpose4_blocked(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %s", format_matrix(d))
    }
}

export function test_transpose5a_blocked(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    t.common.logf("Input matrix is %s", format_matrix(d))
    transpose5a_blocked(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %s", format_matrix(d))
    }
}

export function test_transpose5b_blocked(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    t.common.logf("Input matrix is %s", format_matrix(d))
    transpose5b_blocked(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %s", format_matrix(d))
    }
}

export function test_transpose_tiled4(mutable t: &testing::T) {
    let d = dupe(nine_matrix)
    transpose_tiled4(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %v", d)
    }
}

export function test_transpose_tiled8(mutable t: &testing::T) {
    let d = dupe(thirty_matrix)
    transpose_tiled8(d)
    if not is_transposed(d) {
        t.common.errorf("d is not transposed, d = %v", d)
    }
}

function format_matrix(m: [[int32]]) -> string {
    let mutable s = ""
    for mi in m {
        s += "\n["
        for t in mi {
            let h = t >> 16
            let l = t & 0xffff
            s += fmt::sprintf(" (%d %d)", h, l)
        }
        s += " ]"
    }
    return s
}

function transpose2_blocked(mutable m: [[int32]]) {
    const B = 2
    let n = m.length()
    let mutable i = 0
    while i <= m.length() - B {
        let mutable r0 = m[i]
        let mutable r1 = m[i + 1]
        if r0.length() < n or r1.length() < n {
            panic("Early bounds check failure")
        }
        let d01 = r0[i + 1]
        let d10 = r1[i]
        (r0[i + 1], r1[i]) = (d10, d01)
        let mutable j = 0
        while j < i {
            let mutable a0 = m[j]
            let mutable a1 = m[j + 1]
            let b00 = a0[i]
            let b01 = a0[i + 1]
            let b10 = a1[i]
            let b11 = a1[i + 1]
            (a0[i], a0[i + 1]) = (r0[j], r1[j])
            (a1[i], a1[i + 1]) = (r0[j + 1], r1[j + 1])
            (r0[j], r0[j + 1]) = (b00, b10)
            (r1[j], r1[j + 1]) = (b01, b11)
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}

function transpose3_blocked(mutable m: [[int32]]) {
    const B = 3
    let n = m.length()
    let mutable i = 0
    while i <= m.length() - B {
        let mutable r0 = m[i]
        let mutable r1 = m[i + 1]
        let mutable r2 = m[i + 2]
        if r0.length() < n or r1.length() < n {
            panic("Early bounds check failure")
        }
        let d01 = r0[i + 1]
        let d10 = r1[i]
        let d02 = r0[i + 2]
        let d20 = r2[i]
        let d12 = r1[i + 2]
        let d21 = r2[i + 1]
        (r0[i + 1], r1[i]) = (d10, d01)
        (r0[i + 2], r2[i]) = (d20, d02)
        (r1[i + 2], r2[i + 1]) = (d21, d12)
        let mutable j = 0
        while j < i {
            let mutable a0 = m[j]
            let mutable a1 = m[j + 1]
            let mutable a2 = m[j + 2]
            let b00 = a0[i]
            let b01 = a0[i + 1]
            let b02 = a0[i + 2]
            let b10 = a1[i]
            let b11 = a1[i + 1]
            let b12 = a1[i + 2]
            let b20 = a2[i]
            let b21 = a2[i + 1]
            let b22 = a2[i + 2]
            (a0[i], a0[i + 1], a0[i + 2]) = (r0[j], r1[j], r2[j])
            (a1[i], a1[i + 1], a1[i + 2]) = (r0[j + 1], r1[j + 1], r2[j + 1])
            (a2[i], a2[i + 1], a2[i + 2]) = (r0[j + 2], r1[j + 2], r2[j + 2])
            (r0[j], r0[j + 1], r0[j + 2]) = (b00, b10, b20)
            (r1[j], r1[j + 1], r1[j + 2]) = (b01, b11, b21)
            (r2[j], r2[j + 1], r2[j + 2]) = (b02, b12, b22)
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}

function transpose4_blocked(mutable m: [[int32]]) {
    const B = 4
    let n = m.length()
    let mutable i = 0
    while i <= m.length() - B {
        let mutable r0 = m[i]
        let mutable r1 = m[i + 1]
        let mutable r2 = m[i + 2]
        let mutable r3 = m[i + 3]
        if r0.length() < n or r1.length() < n or r2.length() < n or r3.length() < n {
            panic("Early bounds check failure")
        }
        let d01 = r0[i + 1]
        let d10 = r1[i]
        let d02 = r0[i + 2]
        let d20 = r2[i]
        let d03 = r0[i + 3]
        let d30 = r3[i]
        let d12 = r1[i + 2]
        let d21 = r2[i + 1]
        let d13 = r1[i + 3]
        let d31 = r3[i + 1]
        let d23 = r2[i + 3]
        let d32 = r3[i + 2]
        (r0[i + 1], r1[i]) = (d10, d01)
        (r0[i + 2], r2[i]) = (d20, d02)
        (r0[i + 3], r3[i]) = (d30, d03)
        (r1[i + 2], r2[i + 1]) = (d21, d12)
        (r1[i + 3], r3[i + 1]) = (d31, d13)
        (r2[i + 3], r3[i + 2]) = (d32, d23)
        let mutable j = 0
        while j < i {
            let mutable a0 = m[j]
            let mutable a1 = m[j + 1]
            let mutable a2 = m[j + 2]
            let mutable a3 = m[j + 3]
            let b00 = a0[i]
            let b01 = a0[i + 1]
            let b02 = a0[i + 2]
            let b03 = a0[i + 3]
            let b10 = a1[i]
            let b11 = a1[i + 1]
            let b12 = a1[i + 2]
            let b13 = a1[i + 3]
            let b20 = a2[i]
            let b21 = a2[i + 1]
            let b22 = a2[i + 2]
            let b23 = a2[i + 3]
            let b30 = a3[i]
            let b31 = a3[i + 1]
            let b32 = a3[i + 2]
            let b33 = a3[i + 3]
            (a0[i], a0[i + 1], a0[i + 2], a0[i + 3]) = (r0[j], r1[j], r2[j], r3[j])
            (a1[i], a1[i + 1], a1[i + 2], a1[i + 3]) = (r0[j + 1], r1[j + 1], r2[j + 1], r3[j + 1])
            (a2[i], a2[i + 1], a2[i + 2], a2[i + 3]) = (r0[j + 2], r1[j + 2], r2[j + 2], r3[j + 2])
            (a3[i], a3[i + 1], a3[i + 2], a3[i + 3]) = (r0[j + 3], r1[j + 3], r2[j + 3], r3[j + 3])
            (r0[j], r0[j + 1], r0[j + 2], r0[j + 3]) = (b00, b10, b20, b30)
            (r1[j], r1[j + 1], r1[j + 2], r1[j + 3]) = (b01, b11, b21, b31)
            (r2[j], r2[j + 1], r2[j + 2], r2[j + 3]) = (b02, b12, b22, b32)
            (r3[j], r3[j + 1], r3[j + 2], r3[j + 3]) = (b03, b13, b23, b33)
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}

function transpose5a_blocked(mutable m: [[int32]]) {
    const B = 5
    let n = m.length()
    let mutable i = 0
    while i <= m.length() - B {
        let mutable r0 = m[i]
        let mutable r1 = m[i + 1]
        let mutable r2 = m[i + 2]
        let mutable r3 = m[i + 3]
        let mutable r4 = m[i + 4]
        if r0.length() < n or r1.length() < n or r2.length() < n or r3.length() < n or r4.length() < n {
            panic("Early bounds check failure")
        }
        let d01 = r0[i + 1]
        let d10 = r1[i]
        let d02 = r0[i + 2]
        let d20 = r2[i]
        let d03 = r0[i + 3]
        let d30 = r3[i]
        let d04 = r0[i + 4]
        let d40 = r4[i]
        let d12 = r1[i + 2]
        let d21 = r2[i + 1]
        let d13 = r1[i + 3]
        let d31 = r3[i + 1]
        let d14 = r1[i + 4]
        let d41 = r4[i + 1]
        let d23 = r2[i + 3]
        let d32 = r3[i + 2]
        let d24 = r2[i + 4]
        let d42 = r4[i + 2]
        let d34 = r3[i + 4]
        let d43 = r4[i + 3]
        (r0[i + 1], r1[i]) = (d10, d01)
        (r0[i + 2], r2[i]) = (d20, d02)
        (r0[i + 3], r3[i]) = (d30, d03)
        (r0[i + 4], r4[i]) = (d40, d04)
        (r1[i + 2], r2[i + 1]) = (d21, d12)
        (r1[i + 3], r3[i + 1]) = (d31, d13)
        (r1[i + 4], r4[i + 1]) = (d41, d14)
        (r2[i + 3], r3[i + 2]) = (d32, d23)
        (r2[i + 4], r4[i + 2]) = (d42, d24)
        (r3[i + 4], r4[i + 3]) = (d43, d34)
        let mutable j = 0
        while j < i {
            let mutable a0 = m[j]
            let mutable a1 = m[j + 1]
            let mutable a2 = m[j + 2]
            let mutable a3 = m[j + 3]
            let mutable a4 = m[j + 4]
            let b00 = a0[i]
            let b01 = a0[i + 1]
            let b02 = a0[i + 2]
            let b03 = a0[i + 3]
            let b04 = a0[i + 4]
            let b10 = a1[i]
            let b11 = a1[i + 1]
            let b12 = a1[i + 2]
            let b13 = a1[i + 3]
            let b14 = a1[i + 4]
            let b20 = a2[i]
            let b21 = a2[i + 1]
            let b22 = a2[i + 2]
            let b23 = a2[i + 3]
            let b24 = a2[i + 4]
            let b30 = a3[i]
            let b31 = a3[i + 1]
            let b32 = a3[i + 2]
            let b33 = a3[i + 3]
            let b34 = a3[i + 4]
            let b40 = a4[i]
            let b41 = a4[i + 1]
            let b42 = a4[i + 2]
            let b43 = a4[i + 3]
            let b44 = a4[i + 4]
            (a0[i], a0[i + 1], a0[i + 2], a0[i + 3], a0[i + 4]) = (r0[j], r1[j], r2[j], r3[j], r4[j])
            (a1[i], a1[i + 1], a1[i + 2], a1[i + 3], a1[i + 4]) = (r0[j + 1], r1[j + 1], r2[j + 1], r3[j + 1], r4[j + 1])
            (a2[i], a2[i + 1], a2[i + 2], a2[i + 3], a2[i + 4]) = (r0[j + 2], r1[j + 2], r2[j + 2], r3[j + 2], r4[j + 2])
            (a3[i], a3[i + 1], a3[i + 2], a3[i + 3], a3[i + 4]) = (r0[j + 3], r1[j + 3], r2[j + 3], r3[j + 3], r4[j + 3])
            (a4[i], a4[i + 1], a4[i + 2], a4[i + 3], a4[i + 4]) = (r0[j + 4], r1[j + 4], r2[j + 4], r3[j + 4], r4[j + 4])
            (r0[j], r0[j + 1], r0[j + 2], r0[j + 3], r0[j + 4]) = (b00, b10, b20, b30, b40)
            (r1[j], r1[j + 1], r1[j + 2], r1[j + 3], r1[j + 4]) = (b01, b11, b21, b31, b41)
            (r2[j], r2[j + 1], r2[j + 2], r2[j + 3], r2[j + 4]) = (b02, b12, b22, b32, b42)
            (r3[j], r3[j + 1], r3[j + 2], r3[j + 3], r3[j + 4]) = (b03, b13, b23, b33, b43)
            (r4[j], r4[j + 1], r4[j + 2], r4[j + 3], r4[j + 4]) = (b04, b14, b24, b34, b44)
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}

// transpose5b_blocked is just like transpose5aBlocked
// but rewritten to reduce register pressure in the
// inner loop.
function transpose5b_blocked(mutable m: [[int32]]) {
    const B = 5
    let n = m.length()
    let mutable i = 0
    while i <= m.length() - B {
        let mutable r0 = m[i]
        let mutable r1 = m[i + 1]
        let mutable r2 = m[i + 2]
        let mutable r3 = m[i + 3]
        let mutable r4 = m[i + 4]
        if r0.length() < n or r1.length() < n or r2.length() < n or r3.length() < n or r4.length() < n {
            panic("Early bounds check failure")
        }
        let d01 = r0[i + 1]
        let d10 = r1[i]
        let d02 = r0[i + 2]
        let d20 = r2[i]
        let d03 = r0[i + 3]
        let d30 = r3[i]
        let d04 = r0[i + 4]
        let d40 = r4[i]
        (r0[i + 1], r1[i]) = (d10, d01)
        (r0[i + 2], r2[i]) = (d20, d02)
        (r0[i + 3], r3[i]) = (d30, d03)
        (r0[i + 4], r4[i]) = (d40, d04)
        let d12 = r1[i + 2]
        let d21 = r2[i + 1]
        let d13 = r1[i + 3]
        let d31 = r3[i + 1]
        let d14 = r1[i + 4]
        let d41 = r4[i + 1]
        (r1[i + 2], r2[i + 1]) = (d21, d12)
        (r1[i + 3], r3[i + 1]) = (d31, d13)
        (r1[i + 4], r4[i + 1]) = (d41, d14)
        let d23 = r2[i + 3]
        let d32 = r3[i + 2]
        let d24 = r2[i + 4]
        let d42 = r4[i + 2]
        (r2[i + 3], r3[i + 2]) = (d32, d23)
        (r2[i + 4], r4[i + 2]) = (d42, d24)
        let d34 = r3[i + 4]
        let d43 = r4[i + 3]
        (r3[i + 4], r4[i + 3]) = (d43, d34)
        let mutable j = 0
        while j < i {
            let mutable a4 = m[j + 4]
            let mutable a0 = m[j]
            let mutable a1 = m[j + 1]
            let mutable a2 = m[j + 2]
            let mutable a3 = m[j + 3]
            let mutable temp0 = a0[i + 4]
            let mutable temp1 = a1[i + 4]
            let mutable temp2 = a2[i + 4]
            let mutable temp3 = a3[i + 4]
            let mutable temp4 = a4[i + 4]
            a4[i + 4] = r4[j + 4]
            a0[i + 4] = r4[j]
            a1[i + 4] = r4[j + 1]
            a2[i + 4] = r4[j + 2]
            a3[i + 4] = r4[j + 3]
            r0[j + 4] = temp0
            r1[j + 4] = temp1
            r2[j + 4] = temp2
            r3[j + 4] = temp3
            r4[j + 4] = temp4
            temp0 = a0[i]
            temp1 = a1[i]
            temp2 = a2[i]
            temp3 = a3[i]
            temp4 = a4[i]
            a4[i] = r0[j + 4]
            a0[i] = r0[j]
            a1[i] = r0[j + 1]
            a2[i] = r0[j + 2]
            a3[i] = r0[j + 3]
            r0[j] = temp0
            r1[j] = temp1
            r2[j] = temp2
            r3[j] = temp3
            r4[j] = temp4
            temp0 = a0[i + 1]
            temp1 = a1[i + 1]
            temp2 = a2[i + 1]
            temp3 = a3[i + 1]
            temp4 = a4[i + 1]
            a4[i + 1] = r1[j + 4]
            a0[i + 1] = r1[j]
            a1[i + 1] = r1[j + 1]
            a2[i + 1] = r1[j + 2]
            a3[i + 1] = r1[j + 3]
            r0[j + 1] = temp0
            r1[j + 1] = temp1
            r2[j + 1] = temp2
            r3[j + 1] = temp3
            r4[j + 1] = temp4
            temp0 = a0[i + 2]
            temp1 = a1[i + 2]
            temp2 = a2[i + 2]
            temp3 = a3[i + 2]
            temp4 = a4[i + 2]
            a4[i + 2] = r2[j + 4]
            a0[i + 2] = r2[j]
            a1[i + 2] = r2[j + 1]
            a2[i + 2] = r2[j + 2]
            a3[i + 2] = r2[j + 3]
            r0[j + 2] = temp0
            r1[j + 2] = temp1
            r2[j + 2] = temp2
            r3[j + 2] = temp3
            r4[j + 2] = temp4
            temp0 = a0[i + 3]
            temp1 = a1[i + 3]
            temp2 = a2[i + 3]
            temp3 = a3[i + 3]
            temp4 = a4[i + 3]
            a4[i + 3] = r3[j + 4]
            a0[i + 3] = r3[j]
            a1[i + 3] = r3[j + 1]
            a2[i + 3] = r3[j + 2]
            a3[i + 3] = r3[j + 3]
            r0[j + 3] = temp0
            r1[j + 3] = temp1
            r2[j + 3] = temp2
            r3[j + 3] = temp3
            r4[j + 3] = temp4
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}

function transpose_tiled4(mutable m: [[int32]]) {
    const B = 4
    let n = m.length()
    let mutable i = 0
    while i < m.length() - (B - 1) {
        let r0 = m[i]
        let r1 = m[i + 1]
        let r2 = m[i + 2]
        let r3 = m[i + 3]
        if r0.length() < n or r1.length() < n or r2.length() < n or r3.length() < n {
            panic("Early bounds check failure")
        }
        let mutable d0 = archsimd::load_int32x4(r0[i..])
        let mutable d1 = archsimd::load_int32x4(r1[i..])
        let mutable d2 = archsimd::load_int32x4(r2[i..])
        let mutable d3 = archsimd::load_int32x4(r3[i..])
        (d0, d1, d2, d3) = transpose4(d0, d1, d2, d3)
        d0.store(r0[i..])
        d1.store(r1[i..])
        d2.store(r2[i..])
        d3.store(r3[i..])
        let mutable j = 0
        while j < i {
            let a0 = m[j]
            let a1 = m[j + 1]
            let a2 = m[j + 2]
            let a3 = m[j + 3]
            let mutable u0 = archsimd::load_int32x4(a0[i..])
            let mutable u1 = archsimd::load_int32x4(a1[i..])
            let mutable u2 = archsimd::load_int32x4(a2[i..])
            let mutable u3 = archsimd::load_int32x4(a3[i..])
            (u0, u1, u2, u3) = transpose4(u0, u1, u2, u3)
            let l0 = archsimd::load_int32x4(r0[j..])
            u0.store(r0[j..])
            let l1 = archsimd::load_int32x4(r1[j..])
            u1.store(r1[j..])
            let l2 = archsimd::load_int32x4(r2[j..])
            u2.store(r2[j..])
            let l3 = archsimd::load_int32x4(r3[j..])
            u3.store(r3[j..])
            (u0, u1, u2, u3) = transpose4(l0, l1, l2, l3)
            u0.store(a0[i..])
            u1.store(a1[i..])
            u2.store(a2[i..])
            u3.store(a3[i..])
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}

function transpose_tiled8(mutable m: [[int32]]) {
    const B = 8
    let n = m.length()
    let mutable i = 0
    while i < m.length() - (B - 1) {
        let r0 = m[i]
        let r1 = m[i + 1]
        let r2 = m[i + 2]
        let r3 = m[i + 3]
        let r4 = m[i + 4]
        let r5 = m[i + 5]
        let r6 = m[i + 6]
        let r7 = m[i + 7]
        if r0.length() < n or r1.length() < n or r2.length() < n or r3.length() < n or r4.length() < n or r5.length() < n or r6.length() < n or r7.length() < n {
            panic("Early bounds check failure")
        }
        let mutable d0 = archsimd::load_int32x8(r0[i..])
        let mutable d1 = archsimd::load_int32x8(r1[i..])
        let mutable d2 = archsimd::load_int32x8(r2[i..])
        let mutable d3 = archsimd::load_int32x8(r3[i..])
        let mutable d4 = archsimd::load_int32x8(r4[i..])
        let mutable d5 = archsimd::load_int32x8(r5[i..])
        let mutable d6 = archsimd::load_int32x8(r6[i..])
        let mutable d7 = archsimd::load_int32x8(r7[i..])
        (d0, d1, d2, d3, d4, d5, d6, d7) = transpose8(d0, d1, d2, d3, d4, d5, d6, d7)
        d0.store(r0[i..])
        d1.store(r1[i..])
        d2.store(r2[i..])
        d3.store(r3[i..])
        d4.store(r4[i..])
        d5.store(r5[i..])
        d6.store(r6[i..])
        d7.store(r7[i..])
        let mutable j = 0
        while j < i {
            let a7 = m[j + 7]
            let a0 = m[j]
            let a1 = m[j + 1]
            let a2 = m[j + 2]
            let a3 = m[j + 3]
            let a4 = m[j + 4]
            let a5 = m[j + 5]
            let a6 = m[j + 6]
            let mutable u0 = archsimd::load_int32x8(a0[i..])
            let mutable u1 = archsimd::load_int32x8(a1[i..])
            let mutable u2 = archsimd::load_int32x8(a2[i..])
            let mutable u3 = archsimd::load_int32x8(a3[i..])
            let mutable u4 = archsimd::load_int32x8(a4[i..])
            let mutable u5 = archsimd::load_int32x8(a5[i..])
            let mutable u6 = archsimd::load_int32x8(a6[i..])
            let mutable u7 = archsimd::load_int32x8(a7[i..])
            (u0, u1, u2, u3, u4, u5, u6, u7) = transpose8(u0, u1, u2, u3, u4, u5, u6, u7)
            let l0 = archsimd::load_int32x8(r0[j..])
            u0.store(r0[j..])
            let l1 = archsimd::load_int32x8(r1[j..])
            u1.store(r1[j..])
            let l2 = archsimd::load_int32x8(r2[j..])
            u2.store(r2[j..])
            let l3 = archsimd::load_int32x8(r3[j..])
            u3.store(r3[j..])
            let l4 = archsimd::load_int32x8(r4[j..])
            u4.store(r4[j..])
            let l5 = archsimd::load_int32x8(r5[j..])
            u5.store(r5[j..])
            let l6 = archsimd::load_int32x8(r6[j..])
            u6.store(r6[j..])
            let l7 = archsimd::load_int32x8(r7[j..])
            u7.store(r7[j..])
            (u0, u1, u2, u3, u4, u5, u6, u7) = transpose8(l0, l1, l2, l3, l4, l5, l6, l7)
            u0.store(a0[i..])
            u1.store(a1[i..])
            u2.store(a2[i..])
            u3.store(a3[i..])
            u4.store(a4[i..])
            u5.store(a5[i..])
            u6.store(a6[i..])
            u7.store(a7[i..])
            j += B
        }
        i += B
    }
    while i < m.length() {
        let mutable j = 0
        let mutable r = m[i]
        while j < i {
            let t = r[j]
            r[j] = m[j][i]
            m[j][i] = t
            j += 1
        }
        i += 1
    }
}
