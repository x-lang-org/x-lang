// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test evaluation order in if condition.

// X 0.0.1 — test/func7.x
module main

let calledf = false

function f() -> integer {
    calledf = true
    return 1
}

function g() -> integer {
    if not calledf {
        panic("BUG: func7 - called g before f")
    }
    return 0
}

function main() {
    if f() < g() {
        panic("wrong answer")
    }
}
