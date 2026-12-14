// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/ldexp.go
module math

import unsafe as _

//go:linkname ldexp math.Ldexp
// ldexp is the inverse of `frexp`.
// It returns frac × 2**exp.
// Special cases are:
// Ldexp(±0, exp) = ±0
// Ldexp(±Inf, exp) = ±Inf
// Ldexp(NaN, exp) = NaN
export function ldexp(frac: float, exp: integer) -> float {
    if HAVE_ARCH_LDEXP {
        return arch_ldexp(frac, exp)
    }
    return ldexp_inner(frac, exp)
}

//go:linkname ldexp_inner math.ldexp
function ldexp_inner(mutable frac: float, mutable exp: integer) -> float {
    when {
        frac == 0 => {
            return frac
        }
        is_inf(frac, 0) or is_nan(frac) => {
            return frac
        }
    }
    let mutable e: integer = 0
    (frac, e) = normalize(frac)
    exp += e
    let mutable x = float64bits(frac)
    exp += (((x >> SHIFT) as integer) & MASK) - BIAS
    if exp < -1075 {
        return copysign(0, frac)
    }
    if exp > 1023 {
        if frac < 0 {
            return inf(-1)
        }
        return inf(1)
    }
    let mutable m: float = 1
    if exp < -1022 {
        exp += 53
        m = 1.0 / (1 << 53)
    }
    x &= ~((MASK << SHIFT) as uint64)
    x |= ((exp + BIAS) as uint64) << SHIFT
    return m * float64frombits(x)
}
