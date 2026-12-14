// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue14646.x
module main

import runtime

function main() {
    let mutable file: string = ""
    let mutable line: integer = 0
    function() {
        defer function() {
            (_, file, line, _) = runtime::caller(1)
        }()
    }()
    const EXPECTED = 18
    if line != EXPECTED {
        println("Expected line =", EXPECTED, "but got line =", line, "and file =", file)
    }
}
