// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7995: globals not flushed quickly enough.

// X 0.0.1 — test/fixedbugs/issue7995.x
module main

import fmt

let p = 1

let q = &p

function main() {
    p = 50
    *q = 100
    let s = fmt::sprintln(p, *q)
    if s != "100 100\n" {
        println("BUG:", s)
    }
}
