// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48462.dir/main.x
module main

import fmt
import reflect
import "./a"

function main() {
    let e = [1, 2, 2, 3, 1, 6]
    let got = a::unique(e)
    let want = [1, 2, 3, 6]
    if not reflect::deep_equal(got, want) {
        panic(fmt::sprintf("got %d, want %d", got, want))
    }
}
