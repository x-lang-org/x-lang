// run
// Copyright 2020 The Go Authors. All rights reserved.  Use of this
// source code is governed by a BSD-style license that can be found in
// the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue41239.x
module main

import fmt

function main() {
    const N = 1024
    let a: [integer; N] = ([integer; 1024])::zero()
    let x = a[..<N - 1].with_max_capacity(N).appending_all([9, 9]).capacity()
    let y = a[..<N].clip().appending(9).capacity()
    if x != y {
        panic(fmt::sprintf("different capacity on append: %d vs %d", x, y))
    }
}
