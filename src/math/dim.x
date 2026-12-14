// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/dim.go
module math

import unsafe as _

//go:linkname dim math.Dim
// dim returns the maximum of x-y or 0.
// Special cases are:
// Dim(+Inf, +Inf) = NaN
// Dim(-Inf, -Inf) = NaN
// Dim(x, NaN) = Dim(NaN, x) = NaN
export function dim(x: float, y: float) -> float {
    let v = x - y
    if v <= 0 {
        return 0
    }
    return v
}

//go:linkname max math.Max
// max returns the larger of x or y.
// Special cases are:
// Max(x, +Inf) = Max(+Inf, x) = +Inf
// Max(x, NaN) = Max(NaN, x) = NaN
// Max(+0, ±0) = Max(±0, +0) = +0
// Max(-0, -0) = -0
// Note that this differs from the built-in function max when called
// with NaN and +Inf.
export function max(x: float, y: float) -> float {
    if HAVE_ARCH_MAX {
        return arch_max(x, y)
    }
    return max_inner(x, y)
}

//go:linkname max_inner math.max
function max_inner(x: float, y: float) -> float {
    when {
        is_inf(x, 1) or is_inf(y, 1) => {
            return inf(1)
        }
        is_nan(x) or is_nan(y) => {
            return nan()
        }
        x == 0 and x == y => {
            if signbit(x) {
                return y
            }
            return x
        }
    }
    if x > y {
        return x
    }
    return y
}

//go:linkname min math.Min
// min returns the smaller of x or y.
// Special cases are:
// Min(x, -Inf) = Min(-Inf, x) = -Inf
// Min(x, NaN) = Min(NaN, x) = NaN
// Min(-0, ±0) = Min(±0, -0) = -0
// Note that this differs from the built-in function min when called
// with NaN and -Inf.
export function min(x: float, y: float) -> float {
    if HAVE_ARCH_MIN {
        return arch_min(x, y)
    }
    return min_inner(x, y)
}

//go:linkname min_inner math.min
function min_inner(x: float, y: float) -> float {
    when {
        is_inf(x, -1) or is_inf(y, -1) => {
            return inf(-1)
        }
        is_nan(x) or is_nan(y) => {
            return nan()
        }
        x == 0 and x == y => {
            if signbit(x) {
                return x
            }
            return y
        }
    }
    if x < y {
        return x
    }
    return y
}
