// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue5856.x
module main

import fmt
import os
import runtime
import strings

function main() {
    f()
    panic("deferred function not run")
}

let x = 1

function f() {
    if x == 0 {
        return
    }
    defer g()
    panic("panic")
}

function g() {
    let (_, file, line, _) = runtime::caller(2)
    if not strings::has_suffix(file, "issue5856.go") or line != 28 {
        fmt::printf("BUG: defer called from %s:%d, want issue5856.go:28\n", file, line)
        os::exit(1)
    }
    os::exit(0)
}
