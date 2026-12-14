// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug064.x
module main

function swap(x: integer, y: integer) -> (integer, integer) {
    return (y, x)
}

function main() {
    let mutable a = 1
    let mutable b = 2
    (a, b) = swap(swap(a, b))
    if a != 2 or b != 1 {
        panic("bad swap")
    }
}
