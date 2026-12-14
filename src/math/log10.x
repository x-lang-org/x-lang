// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/log10.go
module math

import unsafe as _

//go:linkname log10 math.Log10
// log10 returns the decimal logarithm of x.
// The special cases are the same as for `log`.
export function log10(x: float) -> float {
    if HAVE_ARCH_LOG10 {
        return arch_log10(x)
    }
    return log10_inner(x)
}

//go:linkname log10_inner math.log10
function log10_inner(x: float) -> float {
    return log(x) * 1 / LN10
}

//go:linkname log2 math.Log2
// log2 returns the binary logarithm of x.
// The special cases are the same as for `log`.
export function log2(x: float) -> float {
    if HAVE_ARCH_LOG2 {
        return arch_log2(x)
    }
    return log2_inner(x)
}

//go:linkname log2_inner math.log2
function log2_inner(x: float) -> float {
    let (frac, exp) = frexp(x)
    if frac == 0.5 {
        return (exp - 1) as float
    }
    return log(frac) * 1 / LN2 + (exp as float)
}
