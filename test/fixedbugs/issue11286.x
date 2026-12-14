// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that pointer bitmaps of types with large scalar tails are
// correctly repeated when unrolled into the heap bitmap.

// X 0.0.1 — test/fixedbugs/issue11286.x
module main

import runtime

export const D = 57

export struct T {
    a: [float; D],
    b: {string: integer},
    c: [float; D],
}

let mutable ts: [T]

function main() {
    ts = ([T])::with_length(4)
    for i in 0..<ts.length() {
        ts[i].b = ({string: integer})::new()
    }
    ts[3].b["abc"] = 42
    runtime::gc()
    if ts[3].b["abc"] != 42 {
        panic("bad field value")
    }
}
