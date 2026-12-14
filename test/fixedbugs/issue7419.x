// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7419: odd behavior for float constants underflowing to 0

// X 0.0.1 — test/fixedbugs/issue7419.x
module main

import os

let x = 1e-779137

let y = 1e-779138

function main() {
    if x != 0 {
        os::exit(1)
    }
    if y != 0 {
        os::exit(2)
    }
}
