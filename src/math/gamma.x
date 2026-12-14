// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/gamma.go
module math

import unsafe as _

//go:linkname gam_p math._gamP
let gam_p = ([float; 7]) { 1.60119522476751861407e-04, 1.19135147006586384913e-03, 1.04213797561761569935e-02, 4.76367800457137231464e-02, 2.07448227648435975150e-01, 4.94214826801497100753e-01, 9.99999999999999996796e-01 }

//go:linkname gam_q math._gamQ
let gam_q = ([float; 8]) { -2.31581873324120129819e-05, 5.39605580493303397842e-04, -4.45641913851797240494e-03, 1.18139785222060435552e-02, 3.58236398605498653373e-02, -2.34591795718243348568e-01, 7.14304917030273074085e-02, 1.00000000000000000320e+00 }

//go:linkname gam_s math._gamS
let gam_s = ([float; 5]) { 7.87311395793093628397e-04, -2.29549961613378126380e-04, -2.68132617805781232825e-03, 3.47222221605458667310e-03, 8.33333333333482257126e-02 }

// Gamma function computed by Stirling's formula.
// The pair of results must be multiplied together to get the actual answer.
// The multiplication is left to the caller so that, if careful, the caller can avoid
// infinity for 172 <= x <= 180.
// The polynomial is valid for 33 <= x <= 172; larger values are only used
// in reciprocal and produce denormalized floats. The lower precision there
// masks any imprecision in the polynomial.
function stirling(x: float) -> (float, float) {
    if x > 200 {
        return (inf(1), 1)
    }
    const SQRT_TWO_PI = 2.506628274631000502417
    const MAX_STIRLING = 143.01608
    let mutable w = 1 / x
    w = 1 + w * ((((gam_s[0] * w + gam_s[1]) * w + gam_s[2]) * w + gam_s[3]) * w + gam_s[4])
    let mutable y1 = exp(x)
    let mutable y2 = 1.0
    if x > MAX_STIRLING {
        let v = pow(x, 0.5 * x - 0.25)
        (y1, y2) = (v, v / y1)
    } else {
        y1 = pow(x, x - 0.5) / y1
    }
    return (y1, SQRT_TWO_PI * w * y2)
}

//go:linkname gamma math.Gamma
// gamma returns the Gamma function of x.
// Special cases are:
// Gamma(+Inf) = +Inf
// Gamma(+0) = +Inf
// Gamma(-0) = -Inf
// Gamma(x) = NaN for integer x < 0
// Gamma(-Inf) = NaN
// Gamma(NaN) = NaN
export function gamma(mutable x: float) -> float {
    const EULER = 0.57721566490153286060651209008240243104215933593992
    when {
        is_neg_int(x) or is_inf(x, -1) or is_nan(x) => {
            return nan()
        }
        is_inf(x, 1) => {
            return inf(1)
        }
        x == 0 => {
            if signbit(x) {
                return inf(-1)
            }
            return inf(1)
        }
    }
    let mutable q = abs(x)
    let mutable p = floor(q)
    if q > 33 {
        if x >= 0 {
            let (y1, y2) = stirling(x)
            return y1 * y2
        }
        let mutable signgam = 1
        {
            let ip = p as int64
            if ip & 1 == 0 {
                signgam = -1
            }
        }
        let mutable z = q - p
        if z > 0.5 {
            p = p + 1
            z = q - p
        }
        z = q * sin(PI * z)
        if z == 0 {
            return inf(signgam)
        }
        let (sq1, sq2) = stirling(q)
        let absz = abs(z)
        let d = absz * sq1 * sq2
        if is_inf(d, 0) {
            z = PI / absz / sq1 / sq2
        } else {
            z = PI / d
        }
        return (signgam as float) * z
    }
    let mutable z = 1.0
    while x >= 3 {
        x = x - 1
        z = z * x
    }
    while x < 0 {
        if x > -1e-09 {
            jump 'small
        }
        z = z / x
        x = x + 1
    }
    while x < 2 {
        if x < 1e-09 {
            jump 'small
        }
        z = z / x
        x = x + 1
    }
    if x == 2 {
        return z
    }
    x = x - 2
    p = (((((x * gam_p[0] + gam_p[1]) * x + gam_p[2]) * x + gam_p[3]) * x + gam_p[4]) * x + gam_p[5]) * x + gam_p[6]
    q = ((((((x * gam_q[0] + gam_q[1]) * x + gam_q[2]) * x + gam_q[3]) * x + gam_q[4]) * x + gam_q[5]) * x + gam_q[6]) * x + gam_q[7]
    return z * p / q
    label 'small:
    if x == 0 {
        return inf(1)
    }
    return z / ((1 + EULER * x) * x)
}

//go:linkname is_neg_int math.isNegInt
function is_neg_int(x: float) -> boolean {
    if x < 0 {
        let (_, xf) = modf(x)
        return xf == 0
    }
    return false
}
