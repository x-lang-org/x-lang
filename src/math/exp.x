// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/exp.go
module math

import unsafe as _

//go:linkname exp math.Exp
// exp returns e**x, the base-e exponential of x.
// Special cases are:
// Exp(+Inf) = +Inf
// Exp(NaN) = NaN
// Very large values overflow to 0 or +Inf.
// Very small values underflow to 1.
export function exp(x: float) -> float {
    if HAVE_ARCH_EXP {
        return arch_exp(x)
    }
    return exp_inner(x)
}

//go:linkname exp_inner math.exp
function exp_inner(x: float) -> float {
    const LN2_HI = 6.93147180369123816490e-01
    const LN2_LO = 1.90821492927058770002e-10
    const LOG2E = 1.44269504088896338700e+00
    const OVERFLOW = 7.09782712893383973096e+02
    const UNDERFLOW = -7.45133219101941108420e+02
    const NEAR_ZERO = 1.0 / (1 << 28)
    when {
        is_nan(x) => {
            return x
        }
        x > OVERFLOW => {
            return inf(1)
        }
        x < UNDERFLOW => {
            return 0
        }
        -NEAR_ZERO < x and x < NEAR_ZERO => {
            return 1 + x
        }
    }
    let mutable k: integer = 0
    when {
        x < 0 => {
            k = (LOG2E * x - 0.5) as integer
        }
        x > 0 => {
            k = (LOG2E * x + 0.5) as integer
        }
    }
    let hi = x - (k as float) * LN2_HI
    let lo = (k as float) * LN2_LO
    return expmulti(hi, lo, k)
}

//go:linkname exp2 math.Exp2
// exp2 returns 2**x, the base-2 exponential of x.
// Special cases are the same as `exp`.
export function exp2(x: float) -> float {
    if HAVE_ARCH_EXP2 {
        return arch_exp2(x)
    }
    return exp2_inner(x)
}

//go:linkname exp2_inner math.exp2
function exp2_inner(x: float) -> float {
    const LN2_HI = 6.93147180369123816490e-01
    const LN2_LO = 1.90821492927058770002e-10
    const OVERFLOW = 1.0239999999999999e+03
    const UNDERFLOW = -1.0740e+03
    when {
        is_nan(x) => {
            return x
        }
        x > OVERFLOW => {
            return inf(1)
        }
        x < UNDERFLOW => {
            return 0
        }
    }
    let mutable k: integer = 0
    when {
        x > 0 => {
            k = (x + 0.5) as integer
        }
        x < 0 => {
            k = (x - 0.5) as integer
        }
    }
    let t = x - (k as float)
    let hi = t * LN2_HI
    let lo = -t * LN2_LO
    return expmulti(hi, lo, k)
}

// exp1 returns e**r × 2**k where r = hi - lo and |r| ≤ ln(2)/2.
function expmulti(hi: float, lo: float, k: integer) -> float {
    const P1 = 1.66666666666666657415e-01
    const P2 = -2.77777777770155933842e-03
    const P3 = 6.61375632143793436117e-05
    const P4 = -1.65339022054652515390e-06
    const P5 = 4.13813679705723846039e-08
    let r = hi - lo
    let t = r * r
    let c = r - t * (P1 + t * (P2 + t * (P3 + t * (P4 + t * P5))))
    let y = 1 - (lo - r * c / (2 - c) - hi)
    return ldexp(y, k)
}
