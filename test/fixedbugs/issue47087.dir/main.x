// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue47087.dir/main.x
module main

import "./a"
import "./b"

function main() {
    if a::f() == b::f() {
        panic("FAIL")
    }
    if a::x == b::x {
        panic("FAIL")
    }
}
