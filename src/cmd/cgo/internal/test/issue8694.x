// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !android && !((ppc64 || ppc64le) && internal)

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue8694.go
module cgotest

import "C" as c
import runtime
import testing

function test8694(mutable t: &testing::T) {
    if runtime::GOARCH == "arm" {
        t.common.skip("test8694 is disabled on ARM because 5l cannot handle thumb library.")
    }
    let x = c::complexfloat(2 + 3i)
    let x2 = x * x
    let cx2 = c::complex_float_squared(x)
    if cx2 != x2 {
        t.common.errorf("C.complexFloatSquared(%v) = %v, want %v", x, cx2, x2)
    }
    let y = c::complexdouble(2 + 3i)
    let y2 = y * y
    let cy2 = c::complex_double_squared(y)
    if cy2 != y2 {
        t.common.errorf("C.complexDoubleSquared(%v) = %v, want %v", y, cy2, y2)
    }
}
