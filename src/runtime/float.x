// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/float.go
module runtime

import unsafe

const FLOAT64_MASK = 0x7FF

const FLOAT64_SHIFT = 64 - 11 - 1

const FLOAT64_BIAS = 1023

let inf = float64frombits(0x7FF0000000000000)

//go:linkname is_nan runtime.isNaN
// is_nan reports whether f is an IEEE 754 “not-a-number” value.
function is_nan(f: float) -> boolean {
    return f != f
}

//go:linkname is_finite runtime.isFinite
// is_finite reports whether f is neither NaN nor an infinity.
function is_finite(f: float) -> boolean {
    return not is_nan(f - f)
}

//go:linkname is_inf runtime.isInf
// is_inf reports whether f is an infinity.
function is_inf(f: float) -> boolean {
    return not is_nan(f) and not is_finite(f)
}

// abs returns the absolute value of x.
// Special cases are:
// abs(±Inf) = +Inf
// abs(NaN) = NaN
function abs(x: float) -> float {
    const SIGN = 1 << 63
    return float64frombits(float64bits(x) & ~(SIGN as uint64))
}

// copysign returns a value with the magnitude
// of x and the sign of y.
function copysign(x: float, y: float) -> float {
    const SIGN = 1 << 63
    return float64frombits((float64bits(x) & ~(SIGN as uint64)) | (float64bits(y) & SIGN))
}

// float64bits returns the IEEE 754 binary representation of f.
function float64bits(mutable f: float) -> uint64 {
    return *((&f) as unsafe::Pointer as &uint64)
}

// float64frombits returns the floating point number corresponding
// the IEEE 754 binary representation b.
function float64frombits(mutable b: uint64) -> float {
    return *((&b) as unsafe::Pointer as &float)
}

// floor returns the greatest integer value less than or equal to x.
// Special cases are:
// floor(±0) = ±0
// floor(±Inf) = ±Inf
// floor(NaN) = NaN
// N.B. Portable floor copied from math. math also has optimized arch-specific
// implementations.
function floor(x: float) -> float {
    if x == 0 or is_nan(x) or is_inf(x) {
        return x
    }
    if x < 0 {
        let (mutable d, fract) = modf(-x)
        if fract != 0.0 {
            d = d + 1
        }
        return -d
    }
    let (d, _) = modf(x)
    return d
}

// ceil returns the least integer value greater than or equal to x.
// Special cases are:
// Ceil(±0) = ±0
// Ceil(±Inf) = ±Inf
// Ceil(NaN) = NaN
// N.B. Portable ceil copied from math. math also has optimized arch-specific
// implementations.
function ceil(x: float) -> float {
    return -floor(-x)
}

// modf returns integer and fractional floating-point numbers
// that sum to f. Both values have the same sign as f.
// Special cases are:
// Modf(±Inf) = ±Inf, NaN
// Modf(NaN) = NaN, NaN
// N.B. Portable modf copied from math. math also has optimized arch-specific
// implementations.
function modf(f: float) -> (float, float) {
    let mutable int_val: float = 0.0
    let mutable frac: float = 0.0
    if f < 1 {
        when {
            f < 0 => {
                (int_val, frac) = modf(-f)
                return (-int_val, -frac)
            }
            f == 0 => {
                return (f, f)
            }
        }
        return (0, f)
    }
    let mutable x = float64bits(f)
    let e = (((x >> FLOAT64_SHIFT) as uint) & FLOAT64_MASK) - FLOAT64_BIAS
    if e < 64 - 12 {
        x &= ~((1 << (64 - 12 - e)) - 1)
    }
    int_val = float64frombits(x)
    frac = f - int_val
    return (int_val, frac)
}
