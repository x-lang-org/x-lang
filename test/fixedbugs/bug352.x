// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug352.x
module main

let mutable x: [[byte; 0]; 10]

let y = ([struct {}])::with_length(10)

function main() {
    if &x[1] != &x[2] {
        println("BUG: bug352 [0]byte")
    }
    if &y[1] != &y[2] {
        println("BUG: bug352 struct{}")
    }
}
