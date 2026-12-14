// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 16948: make sure intrinsified atomic ops won't
// confuse the scheduler.

// X 0.0.1 — test/fixedbugs/issue16948.x
module main

import sync.atomic

function main() {
    f()
}

let mutable x: int32

export type T = [integer; 10]

let mutable sink: &T

function f() -> T {
    let mutable t: T = T::zero()
    atomic::add_int32(&x, 1)
    g(42, 42, 42, 42, 42, &t)
    return t
}

//x:noinline
function g(a: integer, b: integer, c: integer, d: integer, e: integer, p: &T) {
    let t: [integer; 10000] = ([integer; 10000])::zero()
    _ = t
    sink = p
}
