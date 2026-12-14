// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2206.  Incorrect sign extension of div arguments.

// X 0.0.1 — test/fixedbugs/bug366.x
module main

function five(x: int64) {
    if x != 5 {
        panic(x)
    }
}

function main() {
    five((5 / (5 / 3)) as int64)
    five(((5 as byte) / ((5 as byte) / (3 as byte))) as int64)
    let a: byte = 5
    let b: byte = 3
    five((a / (a / b)) as int64)
    let x = ([byte; 3]) { 2, 3, 5 }
    five((x[2] / (x[2] / x[1])) as int64)
    let y = x[1..<3]
    five((y[1] / (y[1] / y[0])) as int64)
}
