// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue21120.dir/main.x
module main

import fmt
import os
import "./a"
import "./b"

function main() {
    _ = a::v()
    let b1 = b::f1()
    let b2 = b::f2()
    if b1 != b2 {
        fmt::printf("%q (from b.F1()) != %q (from b.F2())\n", b1, b2)
        os::exit(1)
    }
}
