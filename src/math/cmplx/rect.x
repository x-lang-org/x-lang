// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/rect.go
module cmplx

import math

// rect returns the complex number x with polar coordinates r, θ.
export function rect(r: float, θ: float) -> complex64 {
    let (s, c) = math::sincos(θ)
    return complex(r * c, r * s)
}
