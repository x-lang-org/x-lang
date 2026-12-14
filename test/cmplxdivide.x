// run cmplxdivide1.go
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Driver for complex division table defined in cmplxdivide1.go
// For details, see the comment at the top of cmplxdivide.c.

// X 0.0.1 — test/cmplxdivide.x
module main

import fmt
import math

function calike(a: complex64, b: complex64) -> boolean {
    if a.imag() != b.imag() and not (math::is_nan(a.imag()) and math::is_nan(b.imag())) {
        return false
    }
    if a.real() != b.real() and not (math::is_nan(a.real()) and math::is_nan(b.real())) {
        return false
    }
    return true
}

function main() {
    let mutable bad = false
    for (_, t) in tests {
        let x = t.f / t.g
        if not calike(x, t.out) {
            if not bad {
                fmt::printf("BUG\n")
                bad = true
            }
            fmt::printf("%v/%v: got %v, want %v\n", t.f, t.g, x, t.out)
        }
    }
    if bad {
        panic("cmplxdivide failed.")
    }
}
