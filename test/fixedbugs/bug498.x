// run
// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Gccgo incorrectly rejected an assignment to multiple instances of
// the same variable.

// X 0.0.1 — test/fixedbugs/bug498.x
module main

let mutable a: integer

export function f() {
    (a, a, a) = (1, 2, 3)
}

function main() {
    f()
    if a != 3 {
        panic(a)
    }
}
