// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/sinh.go
module math

import unsafe as _

//go:linkname sinh math.Sinh
// sinh returns the hyperbolic sine of x.
// Special cases are:
// Sinh(±0) = ±0
// Sinh(±Inf) = ±Inf
// Sinh(NaN) = NaN
export function sinh(x: float) -> float {
    if HAVE_ARCH_SINH {
        return arch_sinh(x)
    }
    return sinh_inner(x)
}

//go:linkname sinh_inner math.sinh
function sinh_inner(mutable x: float) -> float {
    const P0 = -0.6307673640497716991184787251e+6
    const P1 = -0.8991272022039509355398013511e+5
    const P2 = -0.2894211355989563807284660366e+4
    const P3 = -0.2630563213397497062819489e+2
    const Q0 = -0.6307673640497716991212077277e+6
    const Q1 = 0.1521517378790019070696485176e+5
    const Q2 = -0.173678953558233699533450911e+3
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    let mutable temp: float = 0.0
    when {
        x > 21 => {
            temp = exp(x) * 0.5
        }
        x > 0.5 => {
            let ex = exp(x)
            temp = (ex - 1 / ex) * 0.5
        }
        _ => {
            let sq = x * x
            temp = (((P3 * sq + P2) * sq + P1) * sq + P0) * x
            temp = temp / (((sq + Q2) * sq + Q1) * sq + Q0)
        }
    }
    if sign {
        temp = -temp
    }
    return temp
}

//go:linkname cosh math.Cosh
// cosh returns the hyperbolic cosine of x.
// Special cases are:
// Cosh(±0) = 1
// Cosh(±Inf) = +Inf
// Cosh(NaN) = NaN
export function cosh(x: float) -> float {
    if HAVE_ARCH_COSH {
        return arch_cosh(x)
    }
    return cosh_inner(x)
}

//go:linkname cosh_inner math.cosh
function cosh_inner(mutable x: float) -> float {
    x = abs(x)
    if x > 21 {
        return exp(x) * 0.5
    }
    let ex = exp(x)
    return (ex + 1 / ex) * 0.5
}
