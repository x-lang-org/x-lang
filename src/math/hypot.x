// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/hypot.go
module math

import unsafe as _

//go:linkname hypot math.Hypot
// hypot returns [Sqrt](p*p + q*q), taking care to avoid
// unnecessary overflow and underflow.
// Special cases are:
// Hypot(±Inf, q) = +Inf
// Hypot(p, ±Inf) = +Inf
// Hypot(NaN, q) = NaN
// Hypot(p, NaN) = NaN
export function hypot(p: float, q: float) -> float {
    if HAVE_ARCH_HYPOT {
        return arch_hypot(p, q)
    }
    return hypot_inner(p, q)
}

//go:linkname hypot_inner math.hypot
function hypot_inner(mutable p: float, mutable q: float) -> float {
    (p, q) = (abs(p), abs(q))
    when {
        is_inf(p, 1) or is_inf(q, 1) => {
            return inf(1)
        }
        is_nan(p) or is_nan(q) => {
            return nan()
        }
    }
    if p < q {
        (p, q) = (q, p)
    }
    if p == 0 {
        return 0
    }
    q = q / p
    return p * sqrt(1 + q * q)
}
