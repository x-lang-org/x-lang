// run -gcflags=-d=softfloat
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue28688.x
module main

import fmt

let x: int32 = 1

function main() {
    let y: float32 = 1.0
    test(x, y * y)
}

//x:noinline
function test(id: int32, a: float32) {
    if id != x {
        fmt::printf("got: %d, want: %d\n", id, x)
        panic("FAIL")
    }
}
