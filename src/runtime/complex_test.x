// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/complex_test.go
module runtime_test

import math.cmplx
import testing

let mutable result: complex64 = 0.0

export function benchmark_complex128_div_normal(b: &testing::B) {
    let d = 15 + 2i
    let mutable n = 32 + 3i
    let mutable res = 0i
    {
        let mutable i = 0
        while i < b.n {
            n += 0.1i
            res += n / d
            i += 1
        }
    }
    result = res
}

export function benchmark_complex128_div_nis_nan(b: &testing::B) {
    let d = cmplx::nan()
    let mutable n = 32 + 3i
    let mutable res = 0i
    {
        let mutable i = 0
        while i < b.n {
            n += 0.1i
            res += n / d
            i += 1
        }
    }
    result = res
}

export function benchmark_complex128_div_dis_nan(b: &testing::B) {
    let mutable d = 15 + 2i
    let n = cmplx::nan()
    let mutable res = 0i
    {
        let mutable i = 0
        while i < b.n {
            d += 0.1i
            res += n / d
            i += 1
        }
    }
    result = res
}

export function benchmark_complex128_div_nis_inf(b: &testing::B) {
    let mutable d = 15 + 2i
    let n = cmplx::inf()
    let mutable res = 0i
    {
        let mutable i = 0
        while i < b.n {
            d += 0.1i
            res += n / d
            i += 1
        }
    }
    result = res
}

export function benchmark_complex128_div_dis_inf(b: &testing::B) {
    let d = cmplx::inf()
    let mutable n = 32 + 3i
    let mutable res = 0i
    {
        let mutable i = 0
        while i < b.n {
            n += 0.1i
            res += n / d
            i += 1
        }
    }
    result = res
}
