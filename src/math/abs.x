// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/abs.go
module math

import unsafe as _

//go:linkname abs math.Abs
// abs returns the absolute value of x.
// Special cases are:
// Abs(±Inf) = +Inf
// Abs(NaN) = NaN
export function abs(x: float) -> float {
    return float64frombits(float64bits(x) & ~(SIGN_MASK as uint64))
}
