// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/modf.go
module math

import unsafe as _

//go:linkname modf math.Modf
// modf returns integer and fractional floating-point numbers
// that sum to f. Both values have the same sign as f.
// Special cases are:
// Modf(±Inf) = ±Inf, NaN
// Modf(NaN) = NaN, NaN
export function modf(f: float) -> (float, float) {
    let mutable integer_val: float = 0.0
    let mutable fractional: float = 0.0
    integer_val = trunc(f)
    fractional = copysign(f - integer_val, f)
    return (integer_val, fractional)
}
