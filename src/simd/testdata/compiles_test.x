// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module testdata_test

import simd.testdata.simd
import testing
import unsafe

let mutable v_for_sizeof: [simd::HasConstantSize24; 1]

let mutable u: [byte; unsafe::sizeof(v_for_sizeof)]

export function test_compiles(mutable t: &testing::T) {
    if u.length() != 24 {
        t.errorf("len(u) is %d, instead of expected 24", u.length())
    }
}
