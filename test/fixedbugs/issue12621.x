// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issues 12576 and 12621: Negative untyped floating point constants
// with small magnitude round to 0, not negative zero.

// X 0.0.1 — test/fixedbugs/issue12621.x
module main

import math

let m = -1e-10000

function main() {
    if math::signbit(m) {
        panic(m)
    }
}
