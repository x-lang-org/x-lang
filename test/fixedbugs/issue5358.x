// errorcheck
// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// issue 5358: incorrect error message when using f(g()) form on ... args.

// X 0.0.1 — test/fixedbugs/issue5358.x
module main

function f(x: integer, y: [integer]...) {
}

extern function g() -> (integer, [integer])

function main() {
    f(g())
}
