// run
// Copyright 2016 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that inlined struct/array comparisons have the right side-effects.

// X 0.0.1 — test/fixedbugs/issue15303.x
module main

import os

function main() {
    let mutable x: integer = 0
    let f = function() -> [integer; 4] {
        let r: [integer; 4] = ([integer; 4])::zero()
        x += 1
        return r
    }
    _ = f() == f()
    if x != 2 {
        println("f evaluated ", x, " times, want 2")
        os::exit(1)
    }
}
