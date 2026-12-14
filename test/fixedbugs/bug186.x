// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug186.x
module main

export const X = 0

function f(x: integer) {
}

function main() {
    f(X)
    f(0)
    f(X)
}
