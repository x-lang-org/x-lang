// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 1808

// X 0.0.1 — test/fixedbugs/bug356.x
module main

function main() {
    let mutable i: uint64 = 0
    let x: integer = 12345
    {
        let y = x << (i & 5)
        if y != 12345 << 0 {
            println("BUG bug344", y)
            return
        }
    }
    i += 1
    {
        let y = x << (i & 5)
        if y != 12345 << 1 {
            println("BUG bug344a", y)
        }
    }
    i = 70
    {
        let y = x << i
        if y != 0 {
            println("BUG bug344b", y)
        }
    }
    i = 1 << 32
    {
        let y = x << i
        if y != 0 {
            println("BUG bug344c", y)
        }
    }
}
