// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue43633.dir/main.x
module main

import "./a"

let g = a::g()

function main() {
    if not a::f() {
        panic("FAIL")
    }
    if not g() {
        panic("FAIL")
    }
}
