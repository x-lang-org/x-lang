// compile
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug080.x
module main

function f1() -> (integer, float) {
    let x: integer = 0
    let y: float = 0.0
    return (x, y)
}

function f2(x: integer, y: float) {
    return
}

function main() {
    f2(f1())
}
