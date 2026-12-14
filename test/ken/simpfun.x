// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple functions.

// X 0.0.1 — test/ken/simpfun.x
module main

function main() {
    let mutable x: integer = 0
    x = fun(10, 20, 30)
    if x != 60 {
        panic(x)
    }
}

function fun(ia: integer, ib: integer, ic: integer) -> integer {
    let mutable o: integer = 0
    o = ia + ib + ic
    if o != 60 {
        panic(o)
    }
    return o
}
