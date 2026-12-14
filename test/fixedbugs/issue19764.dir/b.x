// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19764.dir/b.x
module main

import "./a"

function main() {
    let x: a::I = &a::T {}
    x.m()
    a::f()
}
