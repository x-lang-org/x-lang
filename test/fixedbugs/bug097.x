// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug097.x
module main

export type A = [integer]

function main() {
    let mutable a: [A; 3] = ([A; 3])::zero()
    {
        let mutable i = 0
        while i < 3 {
            a[i] = [i]
            i += 1
        }
    }
    if a[0][0] != 0 {
        panic("fail a[0][0]")
    }
    if a[1][0] != 1 {
        panic("fail a[1][0]")
    }
    if a[2][0] != 2 {
        panic("fail a[2][0]")
    }
}
