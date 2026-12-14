// build
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug167.x
module main

function f1() {
    struct T {
        x: integer,
    }
}

function f2() {
    struct T {
        x: float,
    }
}

function main() {
    f1()
    f2()
}
