// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue48536.x
module main

import unsafe

let i = 257

function main() {
    let mutable buf: [byte; 10] = ([byte; 10])::zero()
    let p0 = (&buf[0]) as unsafe::Pointer
    let p1 = (&buf[1]) as unsafe::Pointer
    {
        let p = unsafe::add(p0, i as uint8)
        if p != p1 {
            println("FAIL:", p, "!=", p1)
        }
    }
    let mutable x: uint8 = 0
    if i != 0 {
        x = 1
    }
    {
        let p = unsafe::add(p0, x)
        if p != p1 {
            println("FAIL:", p, "!=", p1)
        }
    }
}
