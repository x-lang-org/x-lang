// run
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug317.x
module main

function main() {
    let mutable x: [uint] = [0]
    x[0] &= ~f()
}

function f() -> uint {
    return 1 << 31
}
