// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 2674

// X 0.0.1 — test/fixedbugs/bug399.x
module main

const DOW = "\000\003"

function main() {
    println(DOW[1] as integer)
}
