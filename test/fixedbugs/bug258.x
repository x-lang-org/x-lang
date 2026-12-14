// run
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug258.x
module main

import math

function f() -> float {
    math::pow(2, 2)
    return 1
}

function main() {
    {
        let mutable i = 0
        while i < 10 {
            if -5 < f() {
            } else {
                println("BUG 1")
                return
            }
            if f() > -7 {
            } else {
                println("BUG 2")
            }
            if math::pow(2, 3) != 8 {
                println("BUG 3")
            }
            i += 1
        }
    }
}
