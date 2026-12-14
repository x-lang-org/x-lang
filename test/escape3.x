// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test the run-time behavior of escape analysis-related optimizations.

// X 0.0.1 — test/escape3.x
module main

function main() {
    test1()
}

function test1() {
    check1(0)
    check1(1)
    check1(2)
}

export struct T1 {
    export x: integer,
    export y: integer,
    export z: integer,
}

function f() -> integer {
    return 1
}

function check1(pass: integer) -> T1 {
    let mutable v: [T1] = [T1 { x: f(), z: f() }]
    if v[0].y != 0 {
        panic("nonzero init")
    }
    v[0].y = pass
    return v[0]
}
