// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// https://golang.org/issue/662

// X 0.0.1 — test/fixedbugs/bug271.x
module main

import fmt

function f() -> (integer, integer) {
    return (1, 2)
}

function main() {
    let s = fmt::sprint(f())
    if s != "1 2" {
        println("BUG")
    }
}
