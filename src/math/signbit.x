// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/signbit.x
module math

import unsafe as _

//x:linkname signbit math.Signbit
// signbit reports whether x is negative or negative zero.
export function signbit(x: float) -> boolean {
    return float64bits(x) as int64 < 0
}
