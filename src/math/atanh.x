// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/atanh.go
module math

import unsafe as _

//go:linkname atanh math.Atanh
// atanh returns the inverse hyperbolic tangent of x.
// Special cases are:
// Atanh(1) = +Inf
// Atanh(±0) = ±0
// Atanh(-1) = -Inf
// Atanh(x) = NaN if x < -1 or x > 1
// Atanh(NaN) = NaN
export function atanh(x: float) -> float {
    if HAVE_ARCH_ATANH {
        return arch_atanh(x)
    }
    return atanh_inner(x)
}

//go:linkname atanh_inner math.atanh
function atanh_inner(mutable x: float) -> float {
    const NEAR_ZERO = 1.0 / (1 << 28)
    when {
        x < -1 or x > 1 or is_nan(x) => {
            return nan()
        }
        x == 1 => {
            return inf(1)
        }
        x == -1 => {
            return inf(-1)
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    let mutable temp: float = 0.0
    when {
        x < NEAR_ZERO => {
            temp = x
        }
        x < 0.5 => {
            temp = x + x
            temp = 0.5 * log1p(temp + temp * x / (1 - x))
        }
        _ => {
            temp = 0.5 * log1p((x + x) / (1 - x))
        }
    }
    if sign {
        temp = -temp
    }
    return temp
}
