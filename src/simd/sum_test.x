// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && !amd64

// Translated from go1.27.5 src/simd/sum_test.go
module simd_test

import simd

function sum(x: simd::Float32s) -> float32 {
    return boring_sum(x)
}
