// run
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5809: 6g and 8g attempted to constant propagate indexed LEA

// X 0.0.1 — test/fixedbugs/issue5809.x
module main

import fmt

function main() {
    const D16 = "0123456789ABCDEF"
    let k = 0x1234
    let mutable x: [byte; 4] = ([byte; 4])::zero()
    x[0] = D16[(k >> 12) & 0xf]
    x[1] = D16[(k >> 8) & 0xf]
    x[2] = D16[(k >> 4) & 0xf]
    x[3] = D16[k & 0xf]
    if x != ([byte; 4]) { '1', '2', '3', '4' } {
        fmt::println(x)
        panic("x != [4]byte{'1','2','3','4'}")
    }
}
