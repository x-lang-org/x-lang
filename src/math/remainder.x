// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/remainder.go
module math

import unsafe as _

//go:linkname remainder math.Remainder
// remainder returns the IEEE 754 floating-point remainder of x/y.
// Special cases are:
// Remainder(±Inf, y) = NaN
// Remainder(NaN, y) = NaN
// Remainder(x, 0) = NaN
// Remainder(x, ±Inf) = x
// Remainder(x, NaN) = NaN
export function remainder(x: float, y: float) -> float {
    if HAVE_ARCH_REMAINDER {
        return arch_remainder(x, y)
    }
    return remainder_inner(x, y)
}

//go:linkname remainder_inner math.remainder
function remainder_inner(mutable x: float, mutable y: float) -> float {
    const TINY = 4.45014771701440276618e-308
    const HALF_MAX = MAX_FLOAT64 / 2
    when {
        is_nan(x) or is_nan(y) or is_inf(x, 0) or y == 0 => {
            return nan()
        }
        is_inf(y, 0) => {
            return x
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    if y < 0 {
        y = -y
    }
    if x == y {
        if sign {
            let zero = 0.0
            return -zero
        }
        return 0
    }
    if y <= HALF_MAX {
        x = mod(x, y + y)
    }
    if y < TINY {
        if x + x > y {
            x -= y
            if x + x >= y {
                x -= y
            }
        }
    } else {
        let y_half = 0.5 * y
        if x > y_half {
            x -= y
            if x >= y_half {
                x -= y
            }
        }
    }
    if sign {
        x = -x
    }
    return x
}
