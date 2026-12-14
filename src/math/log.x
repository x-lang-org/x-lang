// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/log.go
module math

import unsafe as _

//go:linkname log math.Log
// log returns the natural logarithm of x.
// Special cases are:
// Log(+Inf) = +Inf
// Log(0) = -Inf
// Log(x < 0) = NaN
// Log(NaN) = NaN
export function log(x: float) -> float {
    if HAVE_ARCH_LOG {
        return arch_log(x)
    }
    return log_inner(x)
}

//go:linkname log_inner math.log
function log_inner(x: float) -> float {
    const LN2_HI = 6.93147180369123816490e-01
    const LN2_LO = 1.90821492927058770002e-10
    const L1 = 6.666666666666735130e-01
    const L2 = 3.999999999940941908e-01
    const L3 = 2.857142874366239149e-01
    const L4 = 2.222219843214978396e-01
    const L5 = 1.818357216161805012e-01
    const L6 = 1.531383769920937332e-01
    const L7 = 1.479819860511658591e-01
    when {
        is_nan(x) or is_inf(x, 1) => {
            return x
        }
        x < 0 => {
            return nan()
        }
        x == 0 => {
            return inf(-1)
        }
    }
    let (mutable f1, mutable ki) = frexp(x)
    if f1 < SQRT2 / 2 {
        f1 *= 2
        ki -= 1
    }
    let f = f1 - 1
    let k = ki as float
    let s = f / (2 + f)
    let s2 = s * s
    let s4 = s2 * s2
    let t1 = s2 * (L1 + s4 * (L3 + s4 * (L5 + s4 * L7)))
    let t2 = s4 * (L2 + s4 * (L4 + s4 * L6))
    let r = t1 + t2
    let hfsq = 0.5 * f * f
    return k * LN2_HI - (hfsq - (s * (hfsq + r) + k * LN2_LO) - f)
}
