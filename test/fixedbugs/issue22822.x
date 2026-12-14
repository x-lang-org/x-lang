// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Check that calling a function shadowing a built-in provides a good
// error message.

// X 0.0.1 — test/fixedbugs/issue22822.x
module main

export function f() {
    let slice = [1, 2, 3]
    _ = slice
    let len = 2 as integer
    println(len(slice))
    const IOTA = 1
    println(IOTA(slice))
}
