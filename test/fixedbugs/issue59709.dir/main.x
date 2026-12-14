// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue59709.dir/main.x
module main

import "./dcache"

function main() {
    let m: dcache::Module = any::zero()
    m.configure("x")
    m.configure("y")
    let e: Error = nil
    m.blurb("x", e)
}
