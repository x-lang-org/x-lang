// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/math/acosh.x
module math

import unsafe as _

//x:linkname acosh math.Acosh
// acosh returns the inverse hyperbolic cosine of x.
// Special cases are:
// Acosh(+Inf) = +Inf
// Acosh(x) = NaN if x < 1
// Acosh(NaN) = NaN
export function acosh(x: float) -> float {
    if HAVE_ARCH_ACOSH {
        return arch_acosh(x)
    }
    return acosh_inner(x)
}

//x:linkname acosh_inner math.acosh
function acosh_inner(x: float) -> float {
    const LARGE = 1 << 28
    when {
        x < 1 or is_nan(x) => {
            return nan()
        }
        x == 1 => {
            return 0
        }
        x >= LARGE => {
            return log(x) + LN2
        }
        x > 2 => {
            return log(2 * x - 1 / (x + sqrt(x * x - 1)))
        }
    }
    let t = x - 1
    return log1p(t + sqrt(2 * t + t * t))
}
