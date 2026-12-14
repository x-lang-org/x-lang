// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && arm64

// Translated from go1.27.5 src/simd/midway_arm64.go
module simd

import internal.cpu
import unsafe as _

const ARCH_HAS_HW_CLMUL = true

//go:linkname arch_max_vector_size simd.archMaxVectorSize
function arch_max_vector_size() -> (integer, integer) {
    let mutable size: integer = 0
    let mutable all_feature_size: integer = 0
    size = 128
    if cpu::arm64.has_pmull {
        all_feature_size = 128
    }
    return (size, all_feature_size)
}
