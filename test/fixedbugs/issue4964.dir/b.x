// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4964.dir/b.x
module main

import "./a"

export function f() {
    let mutable x = 1
    let y = 2
    let mutable t = a::T { pointer: &x }
    a::store(&t)
    _ = y
}

export function g() {
    let x = 3
    let mutable y = 4
    let mutable t = a::T { pointer: &y }
    a::store2(&t)
    _ = x
}

function main() {
    f()
    g()
    let p = a::get()
    let n = *p
    if n != 1 {
        println(n, "!= 1")
        panic("n != 1")
    }
}
