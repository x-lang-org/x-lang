// errorcheck
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 1927.
// gccgo failed to issue the first error below.

// X 0.0.1 — test/fixedbugs/bug421.x
module main

function main() {
    println(1 as integer == 1 as uint)
    let x: integer = 1
    let y: uint = 1
    println(x == y)
}
