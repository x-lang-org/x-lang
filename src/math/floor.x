// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/floor.go
module math

import unsafe as _

//go:linkname floor math.Floor
// floor returns the greatest integer value less than or equal to x.
// Special cases are:
// Floor(±0) = ±0
// Floor(±Inf) = ±Inf
// Floor(NaN) = NaN
export function floor(x: float) -> float {
    if HAVE_ARCH_FLOOR {
        return arch_floor(x)
    }
    return floor_inner(x)
}

//go:linkname floor_inner math.floor
function floor_inner(x: float) -> float {
    if x == 0 or is_nan(x) or is_inf(x, 0) {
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

//go:linkname ceil math.Ceil
// ceil returns the least integer value greater than or equal to x.
// Special cases are:
// Ceil(±0) = ±0
// Ceil(±Inf) = ±Inf
// Ceil(NaN) = NaN
export function ceil(x: float) -> float {
    if HAVE_ARCH_CEIL {
        return arch_ceil(x)
    }
    return ceil_inner(x)
}

//go:linkname ceil_inner math.ceil
function ceil_inner(x: float) -> float {
    return -floor(-x)
}

//go:linkname trunc math.Trunc
// trunc returns the integer value of x.
// Special cases are:
// Trunc(±0) = ±0
// Trunc(±Inf) = ±Inf
// Trunc(NaN) = NaN
export function trunc(x: float) -> float {
    if HAVE_ARCH_TRUNC {
        return arch_trunc(x)
    }
    return trunc_inner(x)
}

//go:linkname trunc_inner math.trunc
function trunc_inner(x: float) -> float {
    if abs(x) < 1 {
        return copysign(0, x)
    }
    let mutable b = float64bits(x)
    let e = (((b >> SHIFT) as uint) & MASK) - BIAS
    if e < 64 - 12 {
        b &= ~((1 << (64 - 12 - e)) - 1)
    }
    return float64frombits(b)
}

//go:linkname round math.Round
// round returns the nearest integer, rounding half away from zero.
// Special cases are:
// Round(±0) = ±0
// Round(±Inf) = ±Inf
// Round(NaN) = NaN
export function round(x: float) -> float {
    let mutable bits = float64bits(x)
    let mutable e = ((bits >> SHIFT) as uint) & MASK
    if e < BIAS {
        bits &= SIGN_MASK
        if e == BIAS - 1 {
            bits |= UVONE
        }
    } else if e < BIAS + SHIFT {
        // Round any abs(x) >= 1 containing a fractional component [0,1).
        // Numbers with larger exponents are returned unchanged since they
        // must be either an integer, infinity, or NaN.
        const HALF = 1 << (SHIFT - 1)
        e -= BIAS
        bits += HALF >> e
        bits &= ~(FRAC_MASK >> e)
    }
    return float64frombits(bits)
}

//go:linkname round_to_even math.RoundToEven
// round_to_even returns the nearest integer, rounding ties to even.
// Special cases are:
// RoundToEven(±0) = ±0
// RoundToEven(±Inf) = ±Inf
// RoundToEven(NaN) = NaN
export function round_to_even(x: float) -> float {
    let mutable bits = float64bits(x)
    let mutable e = ((bits >> SHIFT) as uint) & MASK
    if e >= BIAS {
        // Round abs(x) >= 1.
        // - Large numbers without fractional components, infinity, and NaN are unchanged.
        // - Add 0.499.. or 0.5 before truncating depending on whether the truncated
        // number is even or odd (respectively).
        const HALF_MINUS_ULP = (1 << (SHIFT - 1)) - 1
        e -= BIAS
        bits += (HALF_MINUS_ULP + ((bits >> (SHIFT - e)) & 1)) >> e
        bits &= ~(FRAC_MASK >> e)
    } else if e == BIAS - 1 and bits & FRAC_MASK != 0 {
        bits = (bits & SIGN_MASK) | UVONE
    } else {
        bits &= SIGN_MASK
    }
    return float64frombits(bits)
}
