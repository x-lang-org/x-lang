// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test simple multi-argument multi-valued function.

// X 0.0.1 — test/ken/mfunc.x
module main

function main() {
    let mutable x: integer = 0
    let mutable y: integer = 0
    (x, y) = simple(10, 20, 30)
    if x + y != 65 {
        panic(x + y)
    }
}

function simple(ia: integer, ib: integer, ic: integer) -> (integer, integer) {
    return (ia + 5, ib + ic)
}
