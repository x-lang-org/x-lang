// run
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that float -> integer conversion doesn't clobber
// flags.

// X 0.0.1 — test/fixedbugs/issue39651.x
module main

//x:noinline
function f(x: float, y: float, mutable a: &boolean, mutable b: &boolean, mutable r: &int64) {
    *a = x < y
    *r = x as int64
    *b = x == y
}

function main() {
    let mutable a: boolean = false
    let mutable b: boolean = false
    let mutable r: int64 = 0
    f(1, 1, &a, &b, &r)
    if a or not b {
        panic("comparison incorrect")
    }
}
