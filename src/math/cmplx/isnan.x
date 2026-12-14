// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cmplx/isnan.go
module cmplx

import math

// is_nan reports whether either real(x) or imag(x) is NaN
// and neither is an infinity.
export function is_nan(x: complex64) -> boolean {
    when {
        math::is_inf(x.real(), 0) or math::is_inf(x.imag(), 0) => {
            return false
        }
        math::is_nan(x.real()) or math::is_nan(x.imag()) => {
            return true
        }
    }
    return false
}

// nan returns a complex “not-a-number” value.
export function nan() -> complex64 {
    let nan = math::nan()
    return complex(nan, nan)
}
