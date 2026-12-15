// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build amd64 && goexperiment.simd && !boringcrypto

// X 0.0.2 — src/cmd/compile/internal/amd64/versions_simd_test.x
module amd64_test

import simd.archsimd

//x:noinline
function test_loop2(n: integer, x: float) -> float {
    let mutable r: float = 0.0
    for _ in 0..<n {
        if archsimd::x86.avx2() {
            let mutable v = archsimd::broadcast_float64x2(x)
            v = v.mul(v)
            r += v.get_elem(0)
        }
    }
    return r
}

//x:noinline
function test_loop3(mutable n: integer, x: float) -> float {
    let mutable r: float = 0.0
    if not archsimd::x86.avx2() {
        n = 0
    }
    for _ in 0..<n {
        let mutable v = archsimd::broadcast_float64x2(x)
        v = v.mul(v)
        r += v.get_elem(0)
    }
    return r
}
