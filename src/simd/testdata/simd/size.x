// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build goexperiment.simd

module simd

// _simd mimics the same type definition in the top-level "simd" package
// to test the non-constant-sizeof test.
struct Simd {
    _: [(&Simd) -> &Simd; 0],
}

export struct HasConstantSize24 {
    _: Simd,
    a: uint64,
    b: uint64,
    c: uint64,
}
