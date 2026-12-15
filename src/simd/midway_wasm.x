// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.simd && wasm

// X 0.0.3 — src/simd/midway_wasm.x
module simd

import unsafe as _

const ARCH_HAS_HW_CLMUL = false

//x:linkname arch_max_vector_size simd.archMaxVectorSize
function arch_max_vector_size() -> (integer, integer) {
    return (128, 128)
}
