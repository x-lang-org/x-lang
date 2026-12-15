// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module testdata_test

import simd
import simd.testdata.pkg
import testing
import unsafe

let mutable v: simd::Float32s

export function test_sizeof(mutable t: &testing::T) {
    let mutable f: float32 = 0.0
    let mutable sv0 = (unsafe::sizeof(v) as integer)
    let mutable sv1 = v.len() * (unsafe::sizeof(f) as integer)
    let mutable sv = (unsafe::sizeof(pkg::V) as integer)
    let mutable sf = (unsafe::sizeof(pkg::f()) as integer)
    if sv0 != sv1 {
        t.errorf("sv0=%d and sv1=%d should be equal but are not", sv0, sv1)
    }
    if sf != sv1 {
        t.errorf("sF=%d and sv1=%d should be equal but are not", sf, sv1)
    }
    if sv != sv1 {
        t.errorf("sV=%d and sv1=%d should be equal but are not", sv, sv1)
    }
}
