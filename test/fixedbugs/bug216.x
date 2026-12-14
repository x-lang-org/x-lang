// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Used to be rejected
// https://golang.org/issue/188

// X 0.0.1 — test/fixedbugs/bug216.x
module main

function complex_sqrt(i: integer) -> (integer, integer) {
    return (0, 1)
}

let mutable re

let mutable im

function main() {
    if re != 0 or im != 1 {
        println("BUG: bug216: want 0,-1 have ", re, im)
    }
}
