// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/alias3.dir/c.x
module main

import "./a"
import "./b"

function main() {
    b::f(0)
    0 as int32
    let mutable s: a::S = any::zero()
    s.int = 1
    s.int_alias = s.int
    s.int_alias2 = s.int
    let c: a::Context = b::c
    c
}
