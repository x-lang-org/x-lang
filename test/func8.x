// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test evaluation order.

// X 0.0.1 — test/func8.x
module main

let mutable calledf: integer

function f() -> integer {
    calledf += 1
    return 0
}

function g() -> integer {
    return calledf
}

let mutable xy: string

//x:noinline
function x() -> boolean {
    xy += "x"
    return false
}

//x:noinline
function y() -> string {
    xy += "y"
    return "abc"
}

function main() {
    if f() == g() {
        panic("wrong f,g order")
    }
    if x() == (y() == "abc") {
        panic("wrong compare")
    }
    if xy != "xy" {
        panic("wrong x,y order")
    }
}
