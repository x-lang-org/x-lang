// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug187.x
module main

import os

function main() {
    let a = ([any; 3]) { 1, 2, 3 }
    let mutable n = 1
    for v in a {
        if assert_as<integer>(v) != n {
            println("BUG:", n, assert_as<integer>(v))
            os::exit(0)
        }
        n += 1
    }
}
