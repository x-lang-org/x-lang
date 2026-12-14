// errorcheck
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that > 10 non-syntax errors on the same line
// don't lead to early exit. Specifically, here test
// that we see the initialization error for variable
// s.

// X 0.0.1 — test/fixedbugs/issue14136.x
module main

export struct T {}

function main() {
    let t = T { x: 1, x: 1, x: 1, x: 1, x: 1, x: 1, x: 1, x: 1, x: 1, x: 1 }
    _ = t
    let s: string = 1
    _ = s
}
