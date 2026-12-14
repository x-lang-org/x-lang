// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49241.dir/main.x
module main

import "./b"
import "./c"

function main() {
    if b::g() != c::g() {
        println(b::g(), c::g())
        panic("bad")
    }
    if b::f() != c::f() {
        println(b::f(), c::f())
        panic("bad")
    }
}
