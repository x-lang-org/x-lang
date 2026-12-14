// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue6572.x
module main

function foo() -> (T, T) {
    return (0, 0)
}

function bar() -> (T, string, T) {
    return (0, "", 0)
}

function main() {
    let mutable x: integer = 0
    let mutable y: integer = 0
    let mutable z: integer = 0
    (x, y) = foo()
    (x, y, z) = bar()
    (_, _, _) = (x, y, z)
}
