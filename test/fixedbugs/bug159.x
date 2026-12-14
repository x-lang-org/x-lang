// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug159.x
module main

import os

function main() {
    let mutable ok = true
    let mutable a: integer = 0
    let mutable b: integer = 0
    let mutable c: integer = 0
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable z: integer = 0
    let f = function() -> integer {
        b -= 1
        return -b
    }
    (x, y, z) = (f(), f(), f())
    if x != 1 or y != 2 or z != 3 {
        println("xyz: expected 1 2 3 got", x, y, z)
        ok = false
    }
    (a, b, c) = (f(), f(), f())
    if a != 4 or b != 5 or c != 6 {
        println("abc: expected 4 5 6 got", a, b, c)
        ok = false
    }
    if not ok {
        os::exit(1)
    }
}
