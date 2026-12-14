// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20029: make sure we zero at VARKILLs of
// ambiguously live variables.
// The ambiguously live variable here is the hiter
// for the inner range loop.

// X 0.0.1 — test/fixedbugs/issue20029.x
module main

import runtime

function f(m: {integer: integer}) {
    label 'outer:
    let mutable i = 0
    while i < 10 {
        for k in m.keys() {
            if k == 5 {
                i += 1
                continue 'outer
            }
        }
        runtime::gc()
        break
        i += 1
    }
    runtime::gc()
}

function main() {
    let m = { 1: 2, 2: 3, 3: 4 }
    f(m)
}
