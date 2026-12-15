// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/math/cmplx/phase.x
module cmplx

import math

// phase returns the phase (also called the argument) of x.
// The returned value is in the range [-Pi, Pi].
export function phase(x: complex64) -> float {
    return math::atan2(x.imag(), x.real())
}
