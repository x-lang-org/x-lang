// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && wasm

// Translated from go1.27.5 src/simd/midway_wasm.go
module simd

import unsafe as _

const ARCH_HAS_HW_CLMUL = false

//go:linkname arch_max_vector_size simd.archMaxVectorSize
function arch_max_vector_size() -> (integer, integer) {
    return (128, 128)
}
