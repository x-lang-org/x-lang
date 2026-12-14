// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue4752.x
module main

export function f(xi: any, yi: any) -> uint64 {
    let x = assert_as<uint64>(xi)
    let y = assert_as<uint64>(yi)
    return x & ~y
}

export function g(xi: any, yi: any) -> uint64 {
    return assert_as<uint64>(xi) & ~assert_as<uint64>(yi)
}

function main() {
    let x: uint64 = 0
    let y: uint64 = 1 << 63
    let f_1 = f(x, y)
    let g_1 = g(x, y)
    if f_1 != 0 or g_1 != 0 {
        println("F", f_1, "G", g_1)
        panic("bad")
    }
}
