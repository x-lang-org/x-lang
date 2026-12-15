// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module testdata_test

import simd
import testing
import unsafe

let mutable v_from_simd: [simd::Int8s; 1]

export function test_it_does_not_compile(mutable t: &testing::T) {
    let mutable u_1: [byte; unsafe::sizeof(v_from_simd)] = ([byte; unsafe::sizeof(v_from_simd)])::zero()
    if u_1.length() != 16 {
        println("FAIL")
    }
}
