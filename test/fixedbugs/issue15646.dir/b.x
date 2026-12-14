// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue15646.dir/b.x
module main

import "./a"

function main() {
    if a::f()(a::T {}) != "m" {
        panic(0)
    }
    if a::fp()(nil) != "mp" {
        panic(1)
    }
}
