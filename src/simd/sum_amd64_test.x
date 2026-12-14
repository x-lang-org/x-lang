// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/sum_amd64_test.go
module simd_test

import simd
import simd.archsimd

function sum(x: simd::Float32s) -> float32 {
    when x.to_arch() is {
        archsimd::Float32x8 as a => {
            a = a.concat_add_pairs_grouped(a)
            a = a.concat_add_pairs_grouped(a)
            return a.get_lo().get_elem(0) + a.get_hi().get_elem(0)
        }
        archsimd::Float32x16 as a => {
            let mutable b = a.get_lo().add(a.get_hi())
            b = b.concat_add_pairs_grouped(b)
            b = b.concat_add_pairs_grouped(b)
            return b.get_lo().get_elem(0) + b.get_hi().get_elem(0)
        }
        archsimd::Float32x4 as a => {
            return boring_sum(simd::float32s_from_arch(a))
        }
        _ => {
            return boring_sum(x)
        }
    }
    panic("nope")
}
