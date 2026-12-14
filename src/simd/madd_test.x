// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/madd_test.go
module simd_test

import simd
import testing
import unsafe as _

//go:linkname mul_add simd.mulAdd
//go:noinline
function mul_add(a: simd::Float32s, b: simd::Float32s, c: simd::Float32s) -> simd::Float32s {
    return a.mul_add(b, c)
}

//go:linkname test_mul_add simd.TestMulAdd
export function test_mul_add(mutable t: &testing::T) {
    let a: [float32] = [2, 3, 5, 7]
    let b: [float32] = [11, 13, 17, 19]
    let c: [float32] = [23, 29, 31, 37]
    let (a_1, _) = simd::load_float32s_part(a)
    let (b_1, _) = simd::load_float32s_part(b)
    let (c_1, _) = simd::load_float32s_part(c)
    let d_1 = mul_add(a_1, b_1, c_1)
    let d = ([float32])::with_length(4)
    d_1.store_part(d)
    if d[0] != a[0] * b[0] + c[0] {
        t.errorf("MulAdd test failed, expected %f, got %f", a[0] * b[0] + c[0], d[0])
    }
}
