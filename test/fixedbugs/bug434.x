// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that typed and untyped negative zero floating point constants
// are treated as equivalent to zero constants.

// X 0.0.1 — test/fixedbugs/bug434.x
module main

import math

const ZERO = 0.0

function main() {
    let mutable x = -ZERO
    let mutable b = math::float64bits(x)
    if b != 0 {
        panic(b)
    }
    x = -(ZERO as float)
    b = math::float64bits(x)
    if b != 0 {
        panic(b)
    }
    let v = x
    b = math::float64bits(-v)
    if b != 0x8000000000000000 {
        panic(b)
    }
}
