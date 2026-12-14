// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug010.x
module main

function f(mutable i: integer, mutable f: float) {
    i = 8
    f = 8.0
    return
}

function main() {
    f(3, 5 as float)
}
