// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/log1p.go
module math

import unsafe as _

//go:linkname log1p math.Log1p
// log1p returns the natural logarithm of 1 plus its argument x.
// It is more accurate than [Log](1 + x) when x is near zero.
// Special cases are:
// Log1p(+Inf) = +Inf
// Log1p(±0) = ±0
// Log1p(-1) = -Inf
// Log1p(x < -1) = NaN
// Log1p(NaN) = NaN
export function log1p(x: float) -> float {
    if HAVE_ARCH_LOG1P {
        return arch_log1p(x)
    }
    return log1p_inner(x)
}

//go:linkname log1p_inner math.log1p
function log1p_inner(x: float) -> float {
    const SQRT2_M1 = 4.142135623730950488017e-01
    const SQRT2_HALF_M1 = -2.928932188134524755992e-01
    const SMALL = 1.0 / (1 << 29)
    const TINY = 1.0 / (1 << 54)
    const TWO53 = 1 << 53
    const LN2_HI = 6.93147180369123816490e-01
    const LN2_LO = 1.90821492927058770002e-10
    const LP1 = 6.666666666666735130e-01
    const LP2 = 3.999999999940941908e-01
    const LP3 = 2.857142874366239149e-01
    const LP4 = 2.222219843214978396e-01
    const LP5 = 1.818357216161805012e-01
    const LP6 = 1.531383769920937332e-01
    const LP7 = 1.479819860511658591e-01
    when {
        x < -1 or is_nan(x) => {
            return nan()
        }
        x == -1 => {
            return inf(-1)
        }
        is_inf(x, 1) => {
            return inf(1)
        }
    }
    let absx = abs(x)
    let mutable f: float = 0.0
    let mutable iu: uint64 = 0
    let mutable k = 1
    if absx < SQRT2_M1 {
        if absx < SMALL {
            if absx < TINY {
                return x
            }
            return x - x * x * 0.5
        }
        if x > SQRT2_HALF_M1 {
            k = 0
            f = x
            iu = 1
        }
    }
    let mutable c: float = 0.0
    if k != 0 {
        let mutable u: float = 0.0
        if absx < TWO53 {
            u = 1.0 + x
            iu = float64bits(u)
            k = ((iu >> 52) - 1023) as integer
            if k > 0 {
                c = 1.0 - (u - x)
            } else {
                c = x - (u - 1.0)
            }
            c /= u
        } else {
            u = x
            iu = float64bits(u)
            k = ((iu >> 52) - 1023) as integer
            c = 0
        }
        iu &= 0x000fffffffffffff
        if iu < 0x0006a09e667f3bcd {
            u = float64frombits(iu | 0x3ff0000000000000)
        } else {
            k += 1
            u = float64frombits(iu | 0x3fe0000000000000)
            iu = (0x0010000000000000 - iu) >> 2
        }
        f = u - 1.0
    }
    let hfsq = 0.5 * f * f
    let mutable s: float = 0.0
    let mutable r: float = 0.0
    let mutable z: float = 0.0
    if iu == 0 {
        if f == 0 {
            if k == 0 {
                return 0
            }
            c += (k as float) * LN2_LO
            return (k as float) * LN2_HI + c
        }
        r = hfsq * (1.0 - 0.66666666666666666 * f)
        if k == 0 {
            return f - r
        }
        return (k as float) * LN2_HI - (r - ((k as float) * LN2_LO + c) - f)
    }
    s = f / (2.0 + f)
    z = s * s
    r = z * (LP1 + z * (LP2 + z * (LP3 + z * (LP4 + z * (LP5 + z * (LP6 + z * LP7))))))
    if k == 0 {
        return f - (hfsq - s * (hfsq + r))
    }
    return (k as float) * LN2_HI - (hfsq - (s * (hfsq + r) + (k as float) * LN2_LO + c) - f)
}
