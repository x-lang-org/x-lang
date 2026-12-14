// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/frexp.go
module math

import unsafe as _

//go:linkname frexp math.Frexp
// frexp breaks f into a normalized fraction
// and an integral power of two.
// It returns frac and exp satisfying f == frac × 2**exp,
// with the absolute value of frac in the interval [½, 1).
// Special cases are:
// Frexp(±0) = ±0, 0
// Frexp(±Inf) = ±Inf, 0
// Frexp(NaN) = NaN, 0
export function frexp(f: float) -> (float, integer) {
    if HAVE_ARCH_FREXP {
        return arch_frexp(f)
    }
    return frexp_inner(f)
}

//go:linkname frexp_inner math.frexp
function frexp_inner(mutable f: float) -> (float, integer) {
    let mutable frac: float = 0.0
    let mutable exp: integer = 0
    when {
        f == 0 => {
            return (f, 0)
        }
        is_inf(f, 0) or is_nan(f) => {
            return (f, 0)
        }
    }
    (f, exp) = normalize(f)
    let mutable x = float64bits(f)
    exp += (((x >> SHIFT) & MASK) as integer) - BIAS + 1
    x &= ~((MASK << SHIFT) as uint64)
    x |= (-1 + BIAS) << SHIFT
    frac = float64frombits(x)
    return (frac, exp)
}
