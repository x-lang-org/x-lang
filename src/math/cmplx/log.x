// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/log.go
module cmplx

import math

// log returns the natural logarithm of x.
export function log(x: complex64) -> complex64 {
    return complex(math::log(abs(x)), phase(x))
}

// log10 returns the decimal logarithm of x.
export function log10(x: complex64) -> complex64 {
    let z = log(x)
    return complex(math::LOG10_E * z.real(), math::LOG10_E * z.imag())
}
