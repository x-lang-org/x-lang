// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6513.dir/main.x
module main

import "./a"
import "./b"

function main() {
    let t: a::T = any::zero()
    let u: b::U = any::zero()
    (_, _) = (t, u)
}
