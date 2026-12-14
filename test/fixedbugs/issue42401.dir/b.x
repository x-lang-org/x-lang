// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue42401.dir/b.x
module main

import unsafe as _
import "./a"

//x:linkname s test/a.s
let mutable s: string

function main() {
    if a::get() != "a" {
        panic("FAIL")
    }
    s = "b"
    if a::get() != "b" {
        panic("FAIL")
    }
}
