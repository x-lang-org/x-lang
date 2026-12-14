// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/asinh.go
module math

import unsafe as _

//go:linkname asinh math.Asinh
// asinh returns the inverse hyperbolic sine of x.
// Special cases are:
// Asinh(±0) = ±0
// Asinh(±Inf) = ±Inf
// Asinh(NaN) = NaN
export function asinh(x: float) -> float {
    if HAVE_ARCH_ASINH {
        return arch_asinh(x)
    }
    return asinh_inner(x)
}

//go:linkname asinh_inner math.asinh
function asinh_inner(mutable x: float) -> float {
    const LN2 = 6.93147180559945286227e-01
    const NEAR_ZERO = 1.0 / (1 << 28)
    const LARGE = 1 << 28
    if is_nan(x) or is_inf(x, 0) {
        return x
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    let mutable temp: float = 0.0
    when {
        x > LARGE => {
            temp = log(x) + LN2
        }
        x > 2 => {
            temp = log(2 * x + 1 / (sqrt(x * x + 1) + x))
        }
        x < NEAR_ZERO => {
            temp = x
        }
        _ => {
            temp = log1p(x + x * x / (1 + sqrt(1 + x * x)))
        }
    }
    if sign {
        temp = -temp
    }
    return temp
}
