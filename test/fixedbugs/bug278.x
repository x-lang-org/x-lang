// errorcheck
// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This is a test case for issue 804.

// X 0.0.1 — test/fixedbugs/bug278.x
module main

function f() -> [integer; 10] {
    return ([integer; 10])::zero()
}

let mutable m: {integer: [integer; 10]}

function main() {
    f()[1] = 2
    f()[2..<3][0] = 4
    let mutable x = "abc"
    x[2] = 3
    m[0][5] = 6
}
