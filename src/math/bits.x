// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/bits.go
module math

import unsafe as _

const UVNAN = 0x7FF8000000000001

const UVINF = 0x7FF0000000000000

const UVNEGINF = 0xFFF0000000000000

const UVONE = 0x3FF0000000000000

const MASK = 0x7FF

const SHIFT = 64 - 11 - 1

const BIAS = 1023

const SIGN_MASK = 1 << 63

const FRAC_MASK = (1 << SHIFT) - 1

//go:linkname inf math.Inf
// inf returns positive infinity if sign >= 0, negative infinity if sign < 0.
export function inf(sign: integer) -> float {
    let mutable v: uint64 = 0
    if sign >= 0 {
        v = UVINF
    } else {
        v = UVNEGINF
    }
    return float64frombits(v)
}

//go:linkname nan math.NaN
// nan returns an IEEE 754 “not-a-number” value.
export function nan() -> float {
    return float64frombits(UVNAN)
}

//go:linkname is_nan math.IsNaN
// is_nan reports whether f is an IEEE 754 “not-a-number” value.
export function is_nan(f: float) -> boolean {
    return f != f
}

//go:linkname is_inf math.IsInf
// is_inf reports whether f is an infinity, according to sign.
// If sign > 0, IsInf reports whether f is positive infinity.
// If sign < 0, IsInf reports whether f is negative infinity.
// If sign == 0, IsInf reports whether f is either infinity.
export function is_inf(mutable f: float, sign: integer) -> boolean {
    if sign == 0 {
        f = abs(f)
    } else if sign < 0 {
        f = -f
    }
    return f > MAX_FLOAT64
}

// normalize returns a normal number y and exponent exp
// satisfying x == y × 2**exp. It assumes x is finite and non-zero.
function normalize(x: float) -> (float, integer) {
    const SMALLEST_NORMAL = 2.2250738585072014e-308
    if abs(x) < SMALLEST_NORMAL {
        return (x * (1 << 52), -52)
    }
    return (x, 0)
}
