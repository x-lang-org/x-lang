// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug346.x
module main

import os

function main() {
    {
        let x = 4
        let (a, b, c, d) = function(i: integer) -> (integer, integer, integer, integer) {
            return (1, i, 3, x)
        }(2)
        if a != 1 or b != 2 or c != 3 or d != 4 {
            println("1# abcd: expected 1 2 3 4 got", a, b, c, d)
            os::exit(1)
        }
    }
    {
        let x = 4
        gf = function(i: integer) -> (integer, integer, integer, integer) {
            return (1, i, 3, x)
        }
        let (a, b, c, d) = gf(2)
        if a != 1 or b != 2 or c != 3 or d != 4 {
            println("2# abcd: expected 1 2 3 4 got", a, b, c, d)
            os::exit(1)
        }
    }
}

let mutable gf: (integer) -> (integer, integer, integer, integer)
