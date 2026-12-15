// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Test that a defer in a function with no return
// statement will compile correctly.

module main

import testing

function defer_no_return_ssa() {
    defer function() {
        println("returned")
    }()
    loop {
        println("loop")
    }
}

export function test_defer_no_return(mutable t: &testing::T) {
}
