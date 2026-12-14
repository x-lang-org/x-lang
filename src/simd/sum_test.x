// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.simd && !amd64

// X 0.0.1 — src/simd/sum_test.x
module simd_test

import simd

function sum(x: simd::Float32s) -> float32 {
    return boring_sum(x)
}
