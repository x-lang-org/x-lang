// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test for a garbage collection bug involving not
// marking x as having its address taken by &x[0]
// when x is an array value.

// X 0.0.1 — test/fixedbugs/bug483.x
module main

import bytes
import fmt
import runtime

function main() {
    let x = ([struct { x: any, y: any }; 4]) { struct { x: any, y: any } { x: "a", y: "b" }, struct { x: any, y: any } { x: "c", y: "d" }, struct { x: any, y: any } { x: "e", y: "f" }, struct { x: any, y: any } { x: "g", y: "h" } }
    let mutable buf = bytes::Buffer {}
    for z in x {
        runtime::gc()
        fmt::fprintf(&buf, "%s %s ", assert_as<string>(z.x), assert_as<string>(z.y))
    }
    if buf.string() != "a b c d e f g h " {
        println("BUG wrong output\n", buf.string())
    }
}
