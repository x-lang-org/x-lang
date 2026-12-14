// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug175.x
module main

function f() -> (integer, boolean) {
    return (0, true)
}

function main() {
    let x = f()
    let y = 2
    (_, _) = (x, y)
}
