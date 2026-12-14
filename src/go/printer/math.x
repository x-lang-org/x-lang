// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/printer/math.go
module printer

import math

// log2ish returns a crude approximation to log₂(x).
// The result is only used for heuristic alignment decisions and should
// not be used where precision matters.
// The approximation is guaranteed to produce identical results
// across all architectures.
function log2ish(x: float) -> float {
    let (f, e) = math::frexp(x)
    return (e as float) + 2 * (f - 1)
}

// exp2ish returns a crude approximation to 2**x.
// The result is only used for heuristic alignment decisions and should
// not be used where precision matters.
// The approximation is guaranteed to produce identical results
// across all architectures.
function exp2ish(x: float) -> float {
    let n = math::floor(x)
    let f = x - n
    return math::ldexp(1 + f, n as integer)
}
