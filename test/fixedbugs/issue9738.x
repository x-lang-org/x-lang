// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9738.x
module main

export function f() -> integer {
    let x: integer = 0
    defer function() {
        if x != 42 {
            println("BUG: x =", x)
        }
    }()
    return 42
}

function main() {
    f()
}
