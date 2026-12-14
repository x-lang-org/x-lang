// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18661.x
module main

import fmt
import os

let mutable e: any

let s = struct { a: &integer } {}

let b = e == s

function test(obj: any) {
    if obj != struct { a: &string } {} {
    }
}

let mutable x: integer

function f() -> [string; 2] {
    x += 1
    return ([string; 2]) { "abc", "def" }
}

function main() {
    let e: any = ([string; 2]) { "abc", "def" }
    _ = e == f()
    if x != 1 {
        fmt::println("x=", x)
        os::exit(1)
    }
}
