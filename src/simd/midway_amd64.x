// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/midway_amd64.go
module simd

import internal.cpu
import simd.archsimd
import unsafe as _

const ARCH_HAS_HW_CLMUL = true

//go:linkname arch_max_vector_size simd.archMaxVectorSize
function arch_max_vector_size() -> (integer, integer) {
    let mutable size: integer = 0
    let mutable all_feature_size: integer = 0
    if archsimd::x86.avx() {
        size = 128
        all_feature_size = 128
    }
    if archsimd::x86.avx2() {
        size = 256
        if cpu::x86.has_vpclmulqdq {
            all_feature_size = 256
        }
    }
    if archsimd::x86.avx512() {
        size = 512
        if cpu::x86.has_avx512_vpclmulqdq {
            all_feature_size = 512
        }
    }
    return (size, all_feature_size)
}
