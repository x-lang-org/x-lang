// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/lgamma.go
module math

import unsafe as _

//go:linkname lgam_a math._lgamA
let lgam_a = ([float; 12]) { 7.72156649015328655494e-02, 3.22467033424113591611e-01, 6.73523010531292681824e-02, 2.05808084325167332806e-02, 7.38555086081402883957e-03, 2.89051383673415629091e-03, 1.19270763183362067845e-03, 5.10069792153511336608e-04, 2.20862790713908385557e-04, 1.08011567247583939954e-04, 2.52144565451257326939e-05, 4.48640949618915160150e-05 }

//go:linkname lgam_r math._lgamR
let lgam_r = ([float; 7]) { 1.0, 1.39200533467621045958e+00, 7.21935547567138069525e-01, 1.71933865632803078993e-01, 1.86459191715652901344e-02, 7.77942496381893596434e-04, 7.32668430744625636189e-06 }

//go:linkname lgam_s math._lgamS
let lgam_s = ([float; 7]) { -7.72156649015328655494e-02, 2.14982415960608852501e-01, 3.25778796408930981787e-01, 1.46350472652464452805e-01, 2.66422703033638609560e-02, 1.84028451407337715652e-03, 3.19475326584100867617e-05 }

//go:linkname lgam_t math._lgamT
let lgam_t = ([float; 15]) { 4.83836122723810047042e-01, -1.47587722994593911752e-01, 6.46249402391333854778e-02, -3.27885410759859649565e-02, 1.79706750811820387126e-02, -1.03142241298341437450e-02, 6.10053870246291332635e-03, -3.68452016781138256760e-03, 2.25964780900612472250e-03, -1.40346469989232843813e-03, 8.81081882437654011382e-04, -5.38595305356740546715e-04, 3.15632070903625950361e-04, -3.12754168375120860518e-04, 3.35529192635519073543e-04 }

//go:linkname lgam_u math._lgamU
let lgam_u = ([float; 6]) { -7.72156649015328655494e-02, 6.32827064025093366517e-01, 1.45492250137234768737e+00, 9.77717527963372745603e-01, 2.28963728064692451092e-01, 1.33810918536787660377e-02 }

//go:linkname lgam_v math._lgamV
let lgam_v = ([float; 6]) { 1.0, 2.45597793713041134822e+00, 2.12848976379893395361e+00, 7.69285150456672783825e-01, 1.04222645593369134254e-01, 3.21709242282423911810e-03 }

//go:linkname lgam_w math._lgamW
let lgam_w = ([float; 7]) { 4.18938533204672725052e-01, 8.33333333333329678849e-02, -2.77777777728775536470e-03, 7.93650558643019558500e-04, -5.95187557450339963135e-04, 8.36339918996282139126e-04, -1.63092934096575273989e-03 }

//go:linkname lgamma math.Lgamma
// lgamma returns the natural logarithm and sign (-1 or +1) of [Gamma](x).
// Special cases are:
// Lgamma(+Inf) = +Inf
// Lgamma(0) = +Inf
// Lgamma(-integer) = +Inf
// Lgamma(-Inf) = -Inf
// Lgamma(NaN) = NaN
export function lgamma(mutable x: float) -> (float, integer) {
    let mutable lgamma: float = 0.0
    let mutable sign: integer = 0
    const YMIN = 1.461632144968362245
    const TWO52 = 1 << 52
    const TWO53 = 1 << 53
    const TWO58 = 1 << 58
    const TINY = 1.0 / (1 << 70)
    const TC = 1.46163214496836224576e+00
    const TF = -1.21486290535849611461e-01
    // TT = -(tail of Tf)
    const TT = -3.63867699703950536541e-18
    sign = 1
    when {
        is_nan(x) => {
            lgamma = x
            return (lgamma, sign)
        }
        is_inf(x, 0) => {
            lgamma = x
            return (lgamma, sign)
        }
        x == 0 => {
            lgamma = inf(1)
            return (lgamma, sign)
        }
    }
    let mutable neg = false
    if x < 0 {
        x = -x
        neg = true
    }
    if x < TINY {
        if neg {
            sign = -1
        }
        lgamma = -log(x)
        return (lgamma, sign)
    }
    let mutable nadj: float = 0.0
    if neg {
        if x >= TWO52 {
            lgamma = inf(1)
            return (lgamma, sign)
        }
        let t = sin_pi(x)
        if t == 0 {
            lgamma = inf(1)
            return (lgamma, sign)
        }
        nadj = log(PI / abs(t * x))
        if t < 0 {
            sign = -1
        }
    }
    when {
        x == 1 or x == 2 => {
            lgamma = 0
            return (lgamma, sign)
        }
        x < 2 => {
            let mutable y: float = 0.0
            let mutable i: integer = 0
            if x <= 0.9 {
                lgamma = -log(x)
                when {
                    x >= YMIN - 1 + 0.27 => {
                        y = 1 - x
                        i = 0
                    }
                    x >= YMIN - 1 - 0.27 => {
                        y = x - (TC - 1)
                        i = 1
                    }
                    _ => {
                        y = x
                        i = 2
                    }
                }
            } else {
                lgamma = 0
                when {
                    x >= YMIN + 0.27 => {
                        y = 2 - x
                        i = 0
                    }
                    x >= YMIN - 0.27 => {
                        y = x - TC
                        i = 1
                    }
                    _ => {
                        y = x - 1
                        i = 2
                    }
                }
            }
            when i is {
                0 => {
                    let z = y * y
                    let p1 = lgam_a[0] + z * (lgam_a[2] + z * (lgam_a[4] + z * (lgam_a[6] + z * (lgam_a[8] + z * lgam_a[10]))))
                    let p2 = z * (lgam_a[1] + z * (+lgam_a[3] + z * (lgam_a[5] + z * (lgam_a[7] + z * (lgam_a[9] + z * lgam_a[11])))))
                    let p = y * p1 + p2
                    lgamma += p - 0.5 * y
                }
                1 => {
                    let z = y * y
                    let w = z * y
                    let p1 = lgam_t[0] + w * (lgam_t[3] + w * (lgam_t[6] + w * (lgam_t[9] + w * lgam_t[12])))
                    let p2 = lgam_t[1] + w * (lgam_t[4] + w * (lgam_t[7] + w * (lgam_t[10] + w * lgam_t[13])))
                    let p3 = lgam_t[2] + w * (lgam_t[5] + w * (lgam_t[8] + w * (lgam_t[11] + w * lgam_t[14])))
                    let p = z * p1 - (TT - w * (p2 + y * p3))
                    lgamma += TF + p
                }
                2 => {
                    let p1 = y * (lgam_u[0] + y * (lgam_u[1] + y * (lgam_u[2] + y * (lgam_u[3] + y * (lgam_u[4] + y * lgam_u[5])))))
                    let p2 = 1 + y * (lgam_v[1] + y * (lgam_v[2] + y * (lgam_v[3] + y * (lgam_v[4] + y * lgam_v[5]))))
                    lgamma += -0.5 * y + p1 / p2
                }
            }
        }
        x < 8 => {
            let i = x as integer
            let y = x - (i as float)
            let p = y * (lgam_s[0] + y * (lgam_s[1] + y * (lgam_s[2] + y * (lgam_s[3] + y * (lgam_s[4] + y * (lgam_s[5] + y * lgam_s[6]))))))
            let q = 1 + y * (lgam_r[1] + y * (lgam_r[2] + y * (lgam_r[3] + y * (lgam_r[4] + y * (lgam_r[5] + y * lgam_r[6])))))
            lgamma = 0.5 * y + p / q
            let mutable z = 1.0
            when i is {
                7 => {
                    z *= y + 6
                    {
                        z *= y + 5
                    }
                    {
                        z *= y + 4
                    }
                    {
                        z *= y + 3
                    }
                    {
                        z *= y + 2
                        lgamma += log(z)
                    }
                }
                6 => {
                    z *= y + 5
                    {
                        z *= y + 4
                    }
                    {
                        z *= y + 3
                    }
                    {
                        z *= y + 2
                        lgamma += log(z)
                    }
                }
                5 => {
                    z *= y + 4
                    {
                        z *= y + 3
                    }
                    {
                        z *= y + 2
                        lgamma += log(z)
                    }
                }
                4 => {
                    z *= y + 3
                    {
                        z *= y + 2
                        lgamma += log(z)
                    }
                }
                3 => {
                    z *= y + 2
                    lgamma += log(z)
                }
            }
        }
        x < TWO58 => {
            let t = log(x)
            let z = 1 / x
            let y = z * z
            let w = lgam_w[0] + z * (lgam_w[1] + y * (lgam_w[2] + y * (lgam_w[3] + y * (lgam_w[4] + y * (lgam_w[5] + y * lgam_w[6])))))
            lgamma = (x - 0.5) * (t - 1) + w
        }
        _ => {
            lgamma = x * (log(x) - 1)
        }
    }
    if neg {
        lgamma = nadj - lgamma
    }
    return (lgamma, sign)
}

//go:linkname sin_pi math.sinPi
// sinPi(x) is a helper function for negative x
function sin_pi(mutable x: float) -> float {
    const TWO52 = 1 << 52
    const TWO53 = 1 << 53
    if x < 0.25 {
        return -sin(PI * x)
    }
    let mutable z = floor(x)
    let mutable n: integer = 0
    if z != x {
        x = mod(x, 2)
        n = (x * 4) as integer
    } else {
        if x >= TWO53 {
            x = 0
            n = 0
        } else {
            if x < TWO52 {
                z = x + TWO52
            }
            n = (1 & float64bits(z)) as integer
            x = n as float
            n <<= 2
        }
    }
    when n is {
        0 => {
            x = sin(PI * x)
        }
        1 | 2 => {
            x = cos(PI * (0.5 - x))
        }
        3 | 4 => {
            x = sin(PI * (1 - x))
        }
        5 | 6 => {
            x = -cos(PI * (x - 1.5))
        }
        _ => {
            x = sin(PI * (x - 2))
        }
    }
    return -x
}
