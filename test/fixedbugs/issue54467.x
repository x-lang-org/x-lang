// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54467.x
module main

import fmt

function main() {
    let mutable x: [byte; 64] = ([byte; 64])::zero()
    for i in 0..<x.length() {
        x[i] = i as byte
    }
    let y = x
    x[4..<36].copy_from(x[2..<34])
    *(y[4..<36] as &[byte; 32]) = *(y[2..<34] as &[byte; 32])
    for i in 0..<x.length() {
        if x[i] != y[i] {
            fmt::printf("x[%v] = %v; y[%v] = %v\n", i, x[i], i, y[i])
        }
    }
}
