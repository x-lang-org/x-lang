// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(amd64 && goexperiment.simd && !boringcrypto)

// X 0.0.1 — src/cmd/compile/internal/amd64/versions_nosimd_test.x
module amd64_test

function test_loop2(n: integer, x: float) -> float {
    return 0
}

function test_loop3(n: integer, x: float) -> float {
    return 0
}
