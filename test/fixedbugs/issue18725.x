// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18725.x
module main

import os

function panic_when_not(cond: boolean) {
    if cond {
        os::exit(0)
    } else {
        panic("nilcheck elim failed")
    }
}

function main() {
    let e = nil as &string
    panic_when_not(e == e)
    panic_when_not(*e == *e)
}
