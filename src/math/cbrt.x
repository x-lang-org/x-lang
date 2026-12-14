// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/cbrt.go
module math

import unsafe as _

//go:linkname cbrt math.Cbrt
// cbrt returns the cube root of x.
// Special cases are:
// Cbrt(±0) = ±0
// Cbrt(±Inf) = ±Inf
// Cbrt(NaN) = NaN
export function cbrt(x: float) -> float {
    if HAVE_ARCH_CBRT {
        return arch_cbrt(x)
    }
    return cbrt_inner(x)
}

//go:linkname cbrt_inner math.cbrt
function cbrt_inner(mutable x: float) -> float {
    const B1 = 715094163
    const B2 = 696219795
    const C = 5.42857142857142815906e-01
    const D = -7.05306122448979611050e-01
    const E = 1.41428571428571436819e+00
    const F = 1.60714285714285720630e+00
    const G = 3.57142857142857150787e-01
    const SMALLEST_NORMAL = 2.22507385850720138309e-308
    when {
        x == 0 or is_nan(x) or is_inf(x, 0) => {
            return x
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    let mutable t = float64frombits(float64bits(x) / 3 + (B1 << 32))
    if x < SMALLEST_NORMAL {
        t = (1 << 54) as float
        t *= x
        t = float64frombits(float64bits(t) / 3 + (B2 << 32))
    }
    let mutable r = t * t / x
    let mutable s = C + r * t
    t *= G + F / (s + E + D / s)
    t = float64frombits((float64bits(t) & (0xFFFFFFFFC << 28)) + (1 << 30))
    s = t * t
    r = x / s
    let w = t + t
    r = (r - t) / (w + r)
    t = t + t * r
    if sign {
        t = -t
    }
    return t
}
