// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue1304.x
module main

let a = 1

function main() {
    defer function() {
        recover()
        if a != 2 {
            println("BUG a =", a)
        }
    }()
    a = 2
    let b = a - a
    let c = 4
    a = c / b
    a = 3
}
