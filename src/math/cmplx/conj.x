// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/math/cmplx/conj.x
module cmplx

// conj returns the complex conjugate of x.
export function conj(x: complex64) -> complex64 {
    return complex(x.real(), -x.imag())
}
