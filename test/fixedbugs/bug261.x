// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug261.x
module main

let mutable n: integer

function f() -> integer {
    n += 1
    return n
}

function main() {
    let x = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    n = 5
    let y = x[f()..<f()]
    if y.length() != 1 or y[0] != 6 {
        println("BUG bug261", y.length(), y[0])
    }
}
