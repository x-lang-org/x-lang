// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/expm1.go
module math

import unsafe as _

//go:linkname expm1 math.Expm1
// expm1 returns e**x - 1, the base-e exponential of x minus 1.
// It is more accurate than [Exp](x) - 1 when x is near zero.
// Special cases are:
// Expm1(+Inf) = +Inf
// Expm1(-Inf) = -1
// Expm1(NaN) = NaN
// Very large values overflow to -1 or +Inf.
export function expm1(x: float) -> float {
    if HAVE_ARCH_EXPM1 {
        return arch_expm1(x)
    }
    return expm1_inner(x)
}

//go:linkname expm1_inner math.expm1
function expm1_inner(mutable x: float) -> float {
    const OTHRESHOLD = 7.09782712893383973096e+02
    const LN2_X56 = 3.88162421113569373274e+01
    const LN2_HALF_X3 = 1.03972077083991796413e+00
    const LN2_HALF = 3.46573590279972654709e-01
    const LN2_HI = 6.93147180369123816490e-01
    const LN2_LO = 1.90821492927058770002e-10
    const INV_LN2 = 1.44269504088896338700e+00
    const TINY = 1.0 / (1 << 54)
    // scaled coefficients related to expm1
    const Q1 = -3.33333333333331316428e-02
    const Q2 = 1.58730158725481460165e-03
    const Q3 = -7.93650757867487942473e-05
    const Q4 = 4.00821782732936239552e-06
    const Q5 = -2.01099218183624371326e-07
    when {
        is_inf(x, 1) or is_nan(x) => {
            return x
        }
        is_inf(x, -1) => {
            return -1
        }
    }
    let mutable absx = x
    let mutable sign = false
    if x < 0 {
        absx = -absx
        sign = true
    }
    if absx >= LN2_X56 {
        if sign {
            return -1
        }
        if absx >= OTHRESHOLD {
            return inf(1)
        }
    }
    let mutable c: float = 0.0
    let mutable k: integer = 0
    if absx > LN2_HALF {
        let mutable hi: float = 0.0
        let mutable lo: float = 0.0
        if absx < LN2_HALF_X3 {
            if not sign {
                hi = x - LN2_HI
                lo = LN2_LO
                k = 1
            } else {
                hi = x + LN2_HI
                lo = -LN2_LO
                k = -1
            }
        } else {
            if not sign {
                k = (INV_LN2 * x + 0.5) as integer
            } else {
                k = (INV_LN2 * x - 0.5) as integer
            }
            let t = k as float
            hi = x - t * LN2_HI
            lo = t * LN2_LO
        }
        x = hi - lo
        c = hi - x - lo
    } else if absx < TINY {
        return x
    } else {
        k = 0
    }
    let hfx = 0.5 * x
    let hxs = x * hfx
    let r1 = 1 + hxs * (Q1 + hxs * (Q2 + hxs * (Q3 + hxs * (Q4 + hxs * Q5))))
    let mutable t = 3 - r1 * hfx
    let mutable e = hxs * (r1 - t) / (6.0 - x * t)
    if k == 0 {
        return x - (x * e - hxs)
    }
    e = x * (e - c) - c
    e -= hxs
    when {
        k == -1 => {
            return 0.5 * (x - e) - 0.5
        }
        k == 1 => {
            if x < -0.25 {
                return -2 * (e - (x + 0.5))
            }
            return 1 + 2 * (x - e)
        }
        k <= -2 or k > 56 => {
            let mutable y = 1 - (e - x)
            y = float64frombits(float64bits(y) + ((k as uint64) << 52))
            return y - 1
        }
    }
    if k < 20 {
        let t = float64frombits(0x3ff0000000000000 - (0x20000000000000 >> (k as uint)))
        let mutable y = t - (e - x)
        y = float64frombits(float64bits(y) + ((k as uint64) << 52))
        return y
    }
    t = float64frombits(((0x3ff - k) as uint64) << 52)
    let mutable y = x - (e + t)
    y += 1
    y = float64frombits(float64bits(y) + ((k as uint64) << 52))
    return y
}
