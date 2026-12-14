// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that an incorrect use of the blank identifier is caught.
// Does not compile.

// X 0.0.1 — test/fixedbugs/issue9521.x
module main

function f() -> ([integer], [integer]) {
    return (nil, nil)
}

function g() -> ([integer], float) {
    let x: [integer] = nil
    let y: float = 0.0
    return (x, y)
}

function main() {
    _ = append(f())
    _ = append(g())
}
