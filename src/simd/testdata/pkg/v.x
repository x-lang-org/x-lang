// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module pkg

import simd

export let mutable v: simd::Float32s

export function f() -> simd::Float32s {
    let mutable x: simd::Float32s = simd::Float32s {}
    return x
}
