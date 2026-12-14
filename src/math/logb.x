// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/logb.go
module math

import unsafe as _

//go:linkname logb math.Logb
// logb returns the binary exponent of x.
// Special cases are:
// Logb(±Inf) = +Inf
// Logb(0) = -Inf
// Logb(NaN) = NaN
export function logb(x: float) -> float {
    when {
        x == 0 => {
            return inf(-1)
        }
        is_inf(x, 0) => {
            return inf(1)
        }
        is_nan(x) => {
            return x
        }
    }
    return ilogb_inner(x) as float
}

//go:linkname ilogb math.Ilogb
// ilogb returns the binary exponent of x as an integer.
// Special cases are:
// Ilogb(±Inf) = MaxInt32
// Ilogb(0) = MinInt32
// Ilogb(NaN) = MaxInt32
export function ilogb(x: float) -> integer {
    when {
        x == 0 => {
            return MIN_INT32
        }
        is_nan(x) => {
            return MAX_INT32
        }
        is_inf(x, 0) => {
            return MAX_INT32
        }
    }
    return ilogb_inner(x)
}

//go:linkname ilogb_inner math.ilogb
// ilogb_inner returns the binary exponent of x. It assumes x is finite and
// non-zero.
function ilogb_inner(mutable x: float) -> integer {
    let mutable exp: integer = 0
    (x, exp) = normalize(x)
    return (((float64bits(x) >> SHIFT) & MASK) as integer) - BIAS + exp
}
