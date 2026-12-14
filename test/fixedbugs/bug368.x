// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug368.x
module main

function f(n: integer) -> integer {
    let mutable s = 0
    {
        let mutable i = 0
        while i < n {
            s += i >> 1
            i += 1
        }
    }
    return s
}

function main() {
    let x = -f(100)
    if x != -2450 {
        println(x)
        panic("broken")
    }
}
