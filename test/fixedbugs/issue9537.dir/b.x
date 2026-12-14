// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue9537.dir/b.x
module main

import bytes
import "./a"

export struct X {
    export x: &a::X,
}

export interface Intf {
    function get() -> [byte]
    function ret_ptr(_: integer) -> &integer
    function ret_r_ptr(_: integer) -> (integer, &integer)
}

function main() {
    let x = &a::X { t: ([byte; 32]) { 1, 2, 3, 4 } }
    let ix: Intf = X { x: x }
    let t1 = ix.get()
    let t2 = x.get()
    if not bytes::equal(t1, t2) {
        panic(t1)
    }
    let p1 = ix.ret_ptr(5)
    let p2 = x.ret_ptr(7)
    if *p1 != 6 or *p2 != 8 {
        panic(*p1)
    }
    let (r1, r2) = ix.ret_r_ptr(10)
    let (r3, r4) = x.ret_r_ptr(13)
    if r1 != 11 or *r2 != 11 or r3 != 14 or *r4 != 14 {
        panic("bad RetRPtr")
    }
}
