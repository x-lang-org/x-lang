// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple for loop.

// X 0.0.1 — test/ken/for.x
module main

function main() {
    let mutable t: integer = 0
    let mutable i: integer = 0
    {
        i = 0
        while i < 100 {
            t = t + i
            i = i + 1
        }
    }
    if t != 50 * 99 {
        panic(t)
    }
}
