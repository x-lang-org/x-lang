// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that zero-sized variables get same address as
// runtime.zerobase.

// X 0.0.1 — test/zerosize.x
module main

let mutable x: [integer; 0]

let mutable y: [integer; 0]

let p = &([integer; 0])::zero()

let q = &([integer; 0])::zero()

function main() {
    if &x != &y {
    }
    if p != q {
        print("p=", p, " q=", q, " p==q = ", p == q, "\n")
        panic("FAIL")
    }
    if &x != p {
        print("&x=", &x, " p=", p, " &x==p = ", &x == p, "\n")
        panic("FAIL")
    }
    if &y != p {
        print("&y=", &y, " p=", p, " &y==p = ", &y == p, "\n")
        panic("FAIL")
    }
}
