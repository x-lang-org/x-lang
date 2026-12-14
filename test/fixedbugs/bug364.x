// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug364.x
module main

import fmt

let mutable s: string

function accum(args: [any]...) {
    s += fmt::sprintln(args...)
}

function f() {
    let mutable v = 0.0
    {
        let mutable i = 0
        while i < 3 {
            v += 0.1
            defer accum(v)
            i += 1
        }
    }
}

function main() {
    f()
    if s != "0.30000000000000004\n0.2\n0.1\n" {
        println("BUG: defer")
        print(s)
    }
}
