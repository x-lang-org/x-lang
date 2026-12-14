// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug252.x
module main

function f(args: [integer]...) {
    g(args)
}

function g(args: [any]...) {
    f(args)
}
