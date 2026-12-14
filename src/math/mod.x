// Copyright 2009-2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/mod.go
module math

import unsafe as _

//go:linkname mod math.Mod
// mod returns the floating-point remainder of x/y.
// The magnitude of the result is less than y and its
// sign agrees with that of x.
// Special cases are:
// Mod(±Inf, y) = NaN
// Mod(NaN, y) = NaN
// Mod(x, 0) = NaN
// Mod(x, ±Inf) = x
// Mod(x, NaN) = NaN
export function mod(x: float, y: float) -> float {
    if HAVE_ARCH_MOD {
        return arch_mod(x, y)
    }
    return mod_inner(x, y)
}

//go:linkname mod_inner math.mod
function mod_inner(x: float, mutable y: float) -> float {
    if y == 0 or is_inf(x, 0) or is_nan(x) or is_nan(y) {
        return nan()
    }
    y = abs(y)
    let (yfr, yexp) = frexp(y)
    let mutable r = x
    if x < 0 {
        r = -x
    }
    while r >= y {
        let (rfr, mutable rexp) = frexp(r)
        if rfr < yfr {
            rexp = rexp - 1
        }
        r = r - ldexp(y, rexp - yexp)
    }
    if x < 0 {
        r = -r
    }
    return r
}
