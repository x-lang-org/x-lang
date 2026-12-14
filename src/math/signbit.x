// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/signbit.go
module math

import unsafe as _

//go:linkname signbit math.Signbit
// signbit reports whether x is negative or negative zero.
export function signbit(x: float) -> boolean {
    return float64bits(x) as int64 < 0
}
