// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/math/cmplx/isinf.x
module cmplx

import math

// is_inf reports whether either real(x) or imag(x) is an infinity.
export function is_inf(x: complex64) -> boolean {
    if math::is_inf(x.real(), 0) or math::is_inf(x.imag(), 0) {
        return true
    }
    return false
}

// inf returns a complex infinity, complex(+Inf, +Inf).
export function inf() -> complex64 {
    let inf = math::inf(1)
    return complex(inf, inf)
}
