// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test case for https://golang.org/issue/700

// X 0.0.1 — test/fixedbugs/bug265.x
module main

import os

function f() -> integer {
    let mutable e: integer = 0
    _ = &e
    return 999
}

function main() {
    if f() != 999 {
        os::exit(1)
    }
}
