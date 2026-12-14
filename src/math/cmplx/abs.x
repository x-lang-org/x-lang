// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package cmplx provides basic constants and mathematical functions for
// complex numbers. Special case handling conforms to the C99 standard
// Annex G IEC 60559-compatible complex arithmetic.

// Translated from go1.27.5 src/math/cmplx/abs.go
module cmplx

import math

// abs returns the absolute value (also called the modulus) of x.
export function abs(x: complex64) -> float {
    return math::hypot(x.real(), x.imag())
}
