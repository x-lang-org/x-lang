// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/asin.go
module math

import unsafe as _

//go:linkname asin math.Asin
// asin returns the arcsine, in radians, of x.
// Special cases are:
// Asin(±0) = ±0
// Asin(x) = NaN if x < -1 or x > 1
export function asin(x: float) -> float {
    if HAVE_ARCH_ASIN {
        return arch_asin(x)
    }
    return asin_inner(x)
}

//go:linkname asin_inner math.asin
function asin_inner(mutable x: float) -> float {
    if x == 0 {
        return x
    }
    let mutable sign = false
    if x < 0 {
        x = -x
        sign = true
    }
    if x > 1 {
        return nan()
    }
    let mutable temp = sqrt(1 - x * x)
    if x > 0.7 {
        temp = PI / 2 - satan(temp / x)
    } else {
        temp = satan(x / temp)
    }
    if sign {
        temp = -temp
    }
    return temp
}

//go:linkname acos math.Acos
// acos returns the arccosine, in radians, of x.
// Special case is:
// Acos(x) = NaN if x < -1 or x > 1
export function acos(x: float) -> float {
    if HAVE_ARCH_ACOS {
        return arch_acos(x)
    }
    return acos_inner(x)
}

//go:linkname acos_inner math.acos
function acos_inner(x: float) -> float {
    return PI / 2 - asin(x)
}
