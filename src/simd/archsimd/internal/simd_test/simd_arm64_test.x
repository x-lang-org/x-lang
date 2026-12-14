// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/simd_arm64_test.go
module simd_test

import simd.archsimd
import testing

export function test_lookup_or_zero(t: &testing::T) {
    let x: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let indices: [uint8] = [7, 6, 5, 4, 3, 2, 1, 0, 0xff, 8, 16, 9, 128, 10, 20, 11]
    let want: [uint8] = [8, 7, 6, 5, 4, 3, 2, 1, 0, 9, 0, 10, 0, 11, 0, 12]
    let got = ([uint8])::with_length(x.length())
    archsimd::load_uint8x16(x).lookup_or_zero(archsimd::load_uint8x16(indices)).store(got)
    check_slices(t, got, want)
}

export function test_cl_mul(mutable t: &testing::T) {
    if not archsimd::arm64.pmull() {
        t.common.skip("no carryless multiply")
    }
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
