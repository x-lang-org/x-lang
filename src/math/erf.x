// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/erf.go
module math

import unsafe as _

const ERX = 8.45062911510467529297e-01

// Coefficients for approximation to  erf in [0, 0.84375]
const EFX = 1.28379167095512586316e-01

const EFX8 = 1.02703333676410069053e+00

const PP0 = 1.28379167095512558561e-01

const PP1 = -3.25042107247001499370e-01

const PP2 = -2.84817495755985104766e-02

const PP3 = -5.77027029648944159157e-03

const PP4 = -2.37630166566501626084e-05

const QQ1 = 3.97917223959155352819e-01

const QQ2 = 6.50222499887672944485e-02

const QQ3 = 5.08130628187576562776e-03

const QQ4 = 1.32494738004321644526e-04

const QQ5 = -3.96022827877536812320e-06

// Coefficients for approximation to  erf  in [0.84375, 1.25]
const PA0 = -2.36211856075265944077e-03

const PA1 = 4.14856118683748331666e-01

const PA2 = -3.72207876035701323847e-01

const PA3 = 3.18346619901161753674e-01

const PA4 = -1.10894694282396677476e-01

const PA5 = 3.54783043256182359371e-02

const PA6 = -2.16637559486879084300e-03

const QA1 = 1.06420880400844228286e-01

const QA2 = 5.40397917702171048937e-01

const QA3 = 7.18286544141962662868e-02

const QA4 = 1.26171219808761642112e-01

const QA5 = 1.36370839120290507362e-02

const QA6 = 1.19844998467991074170e-02

// Coefficients for approximation to  erfc in [1.25, 1/0.35]
const RA0 = -9.86494403484714822705e-03

const RA1 = -6.93858572707181764372e-01

const RA2 = -1.05586262253232909814e+01

const RA3 = -6.23753324503260060396e+01

const RA4 = -1.62396669462573470355e+02

const RA5 = -1.84605092906711035994e+02

const RA6 = -8.12874355063065934246e+01

const RA7 = -9.81432934416914548592e+00

const SA1 = 1.96512716674392571292e+01

const SA2 = 1.37657754143519042600e+02

const SA3 = 4.34565877475229228821e+02

const SA4 = 6.45387271733267880336e+02

const SA5 = 4.29008140027567833386e+02

const SA6 = 1.08635005541779435134e+02

const SA7 = 6.57024977031928170135e+00

const SA8 = -6.04244152148580987438e-02

// Coefficients for approximation to  erfc in [1/.35, 28]
const RB0 = -9.86494292470009928597e-03

const RB1 = -7.99283237680523006574e-01

const RB2 = -1.77579549177547519889e+01

const RB3 = -1.60636384855821916062e+02

const RB4 = -6.37566443368389627722e+02

const RB5 = -1.02509513161107724954e+03

const RB6 = -4.83519191608651397019e+02

const SB1 = 3.03380607434824582924e+01

const SB2 = 3.25792512996573918826e+02

const SB3 = 1.53672958608443695994e+03

const SB4 = 3.19985821950859553908e+03

const SB5 = 2.55305040643316442583e+03

const SB6 = 4.74528541206955367215e+02

const SB7 = -2.24409524465858183362e+01

//go:linkname erf math.Erf
// erf returns the error function of x.
// Special cases are:
// Erf(+Inf) = 1
// Erf(-Inf) = -1
// Erf(NaN) = NaN
export function erf(x: float) -> float {
    if HAVE_ARCH_ERF {
        return arch_erf(x)
    }
    return erf_inner(x)
}

//go:linkname erf_inner math.erf
function erf_inner(mutable x: float) -> float {
    const VERY_TINY = 2.848094538889218e-306
    const SMALL = 1.0 / (1 << 28)
    when {
        is_nan(x) => {
            return nan()
        }
        is_inf(x, 1) => {
            return 1
        }
        is_inf(x, -1) => {
            return -1
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    if x < 0.84375 {
        let mutable temp: float = 0.0
        if x < SMALL {
            if x < VERY_TINY {
                temp = 0.125 * (8.0 * x + EFX8 * x)
            } else {
                temp = x + EFX * x
            }
        } else {
            let z = x * x
            let r = PP0 + z * (PP1 + z * (PP2 + z * (PP3 + z * PP4)))
            let s = 1 + z * (QQ1 + z * (QQ2 + z * (QQ3 + z * (QQ4 + z * QQ5))))
            let y = r / s
            temp = x + x * y
        }
        if sign {
            return -temp
        }
        return temp
    }
    if x < 1.25 {
        let s = x - 1
        let p = PA0 + s * (PA1 + s * (PA2 + s * (PA3 + s * (PA4 + s * (PA5 + s * PA6)))))
        let q = 1 + s * (QA1 + s * (QA2 + s * (QA3 + s * (QA4 + s * (QA5 + s * QA6)))))
        if sign {
            return -ERX - p / q
        }
        return ERX + p / q
    }
    if x >= 6 {
        if sign {
            return -1
        }
        return 1
    }
    let s = 1 / (x * x)
    let mutable r_1: float = 0.0
    let mutable s_1: float = 0.0
    if x < 1 / 0.35 {
        r_1 = RA0 + s * (RA1 + s * (RA2 + s * (RA3 + s * (RA4 + s * (RA5 + s * (RA6 + s * RA7))))))
        s_1 = 1 + s * (SA1 + s * (SA2 + s * (SA3 + s * (SA4 + s * (SA5 + s * (SA6 + s * (SA7 + s * SA8)))))))
    } else {
        r_1 = RB0 + s * (RB1 + s * (RB2 + s * (RB3 + s * (RB4 + s * (RB5 + s * RB6)))))
        s_1 = 1 + s * (SB1 + s * (SB2 + s * (SB3 + s * (SB4 + s * (SB5 + s * (SB6 + s * SB7))))))
    }
    let z = float64frombits(float64bits(x) & 0xffffffff00000000)
    let r = exp(-z * z - 0.5625) * exp((z - x) * (z + x) + r_1 / s_1)
    if sign {
        return r / x - 1
    }
    return 1 - r / x
}

//go:linkname erfc math.Erfc
// erfc returns the complementary error function of x.
// Special cases are:
// Erfc(+Inf) = 0
// Erfc(-Inf) = 2
// Erfc(NaN) = NaN
export function erfc(x: float) -> float {
    if HAVE_ARCH_ERFC {
        return arch_erfc(x)
    }
    return erfc_inner(x)
}

//go:linkname erfc_inner math.erfc
function erfc_inner(mutable x: float) -> float {
    const TINY = 1.0 / (1 << 56)
    when {
        is_nan(x) => {
            return nan()
        }
        is_inf(x, 1) => {
            return 0
        }
        is_inf(x, -1) => {
            return 2
        }
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    if x < 0.84375 {
        let mutable temp: float = 0.0
        if x < TINY {
            temp = x
        } else {
            let z = x * x
            let r = PP0 + z * (PP1 + z * (PP2 + z * (PP3 + z * PP4)))
            let s = 1 + z * (QQ1 + z * (QQ2 + z * (QQ3 + z * (QQ4 + z * QQ5))))
            let y = r / s
            if x < 0.25 {
                temp = x + x * y
            } else {
                temp = 0.5 + x * y + x - 0.5
            }
        }
        if sign {
            return 1 + temp
        }
        return 1 - temp
    }
    if x < 1.25 {
        let s = x - 1
        let p = PA0 + s * (PA1 + s * (PA2 + s * (PA3 + s * (PA4 + s * (PA5 + s * PA6)))))
        let q = 1 + s * (QA1 + s * (QA2 + s * (QA3 + s * (QA4 + s * (QA5 + s * QA6)))))
        if sign {
            return 1 + ERX + p / q
        }
        return 1 - ERX - p / q
    }
    if x < 28 {
        let s = 1 / (x * x)
        let mutable r_1: float = 0.0
        let mutable s_1: float = 0.0
        if x < 1 / 0.35 {
            r_1 = RA0 + s * (RA1 + s * (RA2 + s * (RA3 + s * (RA4 + s * (RA5 + s * (RA6 + s * RA7))))))
            s_1 = 1 + s * (SA1 + s * (SA2 + s * (SA3 + s * (SA4 + s * (SA5 + s * (SA6 + s * (SA7 + s * SA8)))))))
        } else {
            if sign and x > 6 {
                return 2
            }
            r_1 = RB0 + s * (RB1 + s * (RB2 + s * (RB3 + s * (RB4 + s * (RB5 + s * RB6)))))
            s_1 = 1 + s * (SB1 + s * (SB2 + s * (SB3 + s * (SB4 + s * (SB5 + s * (SB6 + s * SB7))))))
        }
        let z = float64frombits(float64bits(x) & 0xffffffff00000000)
        let r = exp(-z * z - 0.5625) * exp((z - x) * (z + x) + r_1 / s_1)
        if sign {
            return 2 - r / x
        }
        return r / x
    }
    if sign {
        return 2
    }
    return 0
}
