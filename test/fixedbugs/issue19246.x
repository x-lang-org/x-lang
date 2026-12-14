// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 19246: Failed to evaluate some zero-sized values
// when converting them to interfaces.

// X 0.0.1 — test/fixedbugs/issue19246.x
module main

import os

export struct B {}

//x:noinline
function f(i: any) {
}

function main() {
    defer function() {
        if recover() == nil {
            println("expected nil pointer dereference panic")
            os::exit(1)
        }
    }()
    let b: &B = nil
    f(*b)
}
