// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that type substitution works and export/import works correctly even for a
// generic type that has multiple blank type params.

// X 0.0.1 — test/typeparam/issue50481c.dir/main.x
module main

import "./a"
import fmt

function main() {
    let x: a::T<integer, a::Myint, string> = any::zero()
    fmt::printf("%v\n", x)
}
