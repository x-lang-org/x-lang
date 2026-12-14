// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue32901.dir/main.x
module main

import reflect
import "./c"

function main() {
    let x = c::f()
    let p = c::p()
    let t = reflect::pointer_to(reflect::type_of(x))
    let tp = reflect::type_of(p)
    if t != tp {
        panic("FAIL")
    }
}
