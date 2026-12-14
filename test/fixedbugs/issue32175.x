// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32175.x
module main

function f() -> integer {
    let x: integer = 0
    defer function() -> () -> unit {
        return function() {
            println(x)
        }
    }()()
    return 42
}

function main() {
    f()
}
