// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/pow.go
module math

import unsafe as _

//go:linkname is_odd_int math.isOddInt
function is_odd_int(x: float) -> boolean {
    if abs(x) >= 1 << 53 {
        return false
    }
    let (xi, xf) = modf(x)
    return xf == 0 and (xi as int64) & 1 == 1
}

//go:linkname pow math.Pow
// pow returns x**y, the base-x exponential of y.
// Special cases are (in order):
// Pow(x, ±0) = 1 for any x
// Pow(1, y) = 1 for any y
// Pow(x, 1) = x for any x
// Pow(NaN, y) = NaN
// Pow(x, NaN) = NaN
// Pow(±0, y) = ±Inf for y an odd integer < 0
// Pow(±0, -Inf) = +Inf
// Pow(±0, +Inf) = +0
// Pow(±0, y) = +Inf for finite y < 0 and not an odd integer
// Pow(±0, y) = ±0 for y an odd integer > 0
// Pow(±0, y) = +0 for finite y > 0 and not an odd integer
// Pow(-1, ±Inf) = 1
// Pow(x, +Inf) = +Inf for |x| > 1
// Pow(x, -Inf) = +0 for |x| > 1
// Pow(x, +Inf) = +0 for |x| < 1
// Pow(x, -Inf) = +Inf for |x| < 1
// Pow(+Inf, y) = +Inf for y > 0
// Pow(+Inf, y) = +0 for y < 0
// Pow(-Inf, y) = Pow(-0, -y)
// Pow(x, y) = NaN for finite x < 0 and finite non-integer y
export function pow(x: float, y: float) -> float {
    if HAVE_ARCH_POW {
        return arch_pow(x, y)
    }
    return pow_inner(x, y)
}

//go:linkname pow_inner math.pow
function pow_inner(x: float, y: float) -> float {
    when {
        y == 0 or x == 1 => {
            return 1
        }
        y == 1 => {
            return x
        }
        is_nan(x) or is_nan(y) => {
            return nan()
        }
        x == 0 => {
            when {
                y < 0 => {
                    if signbit(x) and is_odd_int(y) {
                        return inf(-1)
                    }
                    return inf(1)
                }
                y > 0 => {
                    if signbit(x) and is_odd_int(y) {
                        return x
                    }
                    return 0
                }
            }
        }
        is_inf(y, 0) => {
            when {
                x == -1 => {
                    return 1
                }
                (abs(x) < 1) == is_inf(y, 1) => {
                    return 0
                }
                _ => {
                    return inf(1)
                }
            }
        }
        is_inf(x, 0) => {
            if is_inf(x, -1) {
                return pow(1 / x, -y)
            }
            when {
                y < 0 => {
                    return 0
                }
                y > 0 => {
                    return inf(1)
                }
            }
        }
        y == 0.5 => {
            return sqrt(x)
        }
        y == -0.5 => {
            return 1 / sqrt(x)
        }
    }
    let (mutable yi, mutable yf) = modf(abs(y))
    if yf != 0 and x < 0 {
        return nan()
    }
    if yi >= 1 << 63 {
        when {
            x == -1 => {
                return 1
            }
            (abs(x) < 1) == (y > 0) => {
                return 0
            }
            _ => {
                return inf(1)
            }
        }
    }
    let mutable a1 = 1.0
    let mutable ae = 0
    if yf != 0 {
        if yf > 0.5 {
            yf -= 1
            yi += 1
        }
        a1 = exp(yf * log(x))
    }
    let (mutable x1, mutable xe) = frexp(x)
    {
        let mutable i = yi as int64
        while i != 0 {
            if xe < -1 << 12 or 1 << 12 < xe {
                ae += xe
                break
            }
            if i & 1 == 1 {
                a1 *= x1
                ae += xe
            }
            x1 *= x1
            xe <<= 1
            if x1 < .5 {
                x1 += x1
                xe -= 1
            }
            i >>= 1
        }
    }
    if y < 0 {
        a1 = 1 / a1
        ae = -ae
    }
    return ldexp(a1, ae)
}
