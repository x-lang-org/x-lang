// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/sqrt.go
module math

import unsafe as _

//go:linkname sqrt math.Sqrt
// sqrt returns the square root of x.
// Special cases are:
// Sqrt(+Inf) = +Inf
// Sqrt(±0) = ±0
// Sqrt(x < 0) = NaN
// Sqrt(NaN) = NaN
export function sqrt(x: float) -> float {
    return sqrt_inner(x)
}

//go:linkname sqrt_inner math.sqrt
function sqrt_inner(x: float) -> float {
    when {
        x == 0 or is_nan(x) or is_inf(x, 1) => {
            return x
        }
        x < 0 => {
            return nan()
        }
    }
    let mutable ix = float64bits(x)
    let mutable exp = ((ix >> SHIFT) & MASK) as integer
    if exp == 0 {
        while ix & (1 << SHIFT) == 0 {
            ix <<= 1
            exp -= 1
        }
        exp += 1
    }
    exp -= BIAS
    ix &= ~((MASK << SHIFT) as uint64)
    ix |= 1 << SHIFT
    if exp & 1 == 1 {
        ix <<= 1
    }
    exp >>= 1
    ix <<= 1
    let mutable q: uint64 = 0
    let mutable s: uint64 = 0
    let mutable r = (1 << (SHIFT + 1)) as uint64
    while r != 0 {
        let t = s + r
        if t <= ix {
            s = t + r
            ix -= t
            q += r
        }
        ix <<= 1
        r >>= 1
    }
    if ix != 0 {
        q += q & 1
    }
    ix = (q >> 1) + (((exp - 1 + BIAS) as uint64) << SHIFT)
    return float64frombits(ix)
}
