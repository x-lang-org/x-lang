// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/atan.go
module math

import unsafe as _

// xatan evaluates a series valid in the range [0, 0.66].
function xatan(x: float) -> float {
    const P0 = -8.750608600031904122785e-01
    const P1 = -1.615753718733365076637e+01
    const P2 = -7.500855792314704667340e+01
    const P3 = -1.228866684490136173410e+02
    const P4 = -6.485021904942025371773e+01
    const Q0 = +2.485846490142306297962e+01
    const Q1 = +1.650270098316988542046e+02
    const Q2 = +4.328810604912902668951e+02
    const Q3 = +4.853903996359136964868e+02
    const Q4 = +1.945506571482613964425e+02
    let mutable z = x * x
    z = z * ((((P0 * z + P1) * z + P2) * z + P3) * z + P4) / (((((z + Q0) * z + Q1) * z + Q2) * z + Q3) * z + Q4)
    z = x * z + x
    return z
}

// satan reduces its argument (known to be positive)
// to the range [0, 0.66] and calls xatan.
function satan(x: float) -> float {
    const MOREBITS = 6.123233995736765886130e-17
    const TAN3PIO8 = 2.41421356237309504880
    if x <= 0.66 {
        return xatan(x)
    }
    if x > TAN3PIO8 {
        return PI / 2 - xatan(1 / x) + MOREBITS
    }
    return PI / 4 + xatan((x - 1) / (x + 1)) + 0.5 * MOREBITS
}

//go:linkname atan math.Atan
// atan returns the arctangent, in radians, of x.
// Special cases are:
// Atan(±0) = ±0
// Atan(±Inf) = ±Pi/2
export function atan(x: float) -> float {
    if HAVE_ARCH_ATAN {
        return arch_atan(x)
    }
    return atan_inner(x)
}

//go:linkname atan_inner math.atan
function atan_inner(x: float) -> float {
    if x == 0 {
        return x
    }
    if x > 0 {
        return satan(x)
    }
    return -satan(-x)
}
