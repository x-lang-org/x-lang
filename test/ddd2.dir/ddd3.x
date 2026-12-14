// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that variadic functions work across package boundaries.

// X 0.0.1 — test/ddd2.dir/ddd3.x
module main

function main() {
    {
        let x = ddd.sum(1, 2, 3)
        if x != 6 {
            println("ddd.Sum 6", x)
            panic("fail")
        }
    }
    {
        let x = ddd.sum()
        if x != 0 {
            println("ddd.Sum 0", x)
            panic("fail")
        }
    }
    {
        let x = ddd.sum(10)
        if x != 10 {
            println("ddd.Sum 10", x)
            panic("fail")
        }
    }
    {
        let x = ddd.sum(1, 8)
        if x != 9 {
            println("ddd.Sum 9", x)
            panic("fail")
        }
    }
}
