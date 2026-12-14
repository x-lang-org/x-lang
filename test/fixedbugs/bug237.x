// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug237.x
module main

import fmt

let indent: uint = 10

function main() {
    const DOTS = ". . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . " + ". . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . . "
    const N = DOTS.length() as uint
    let mutable i = 2 * indent
    let mutable s: string = ""
    while i > N {
        s += fmt::sprint(DOTS)
        i -= N
    }
    s += DOTS[0..<i]
    if s != ". . . . . . . . . . " {
        panic(s)
    }
}
