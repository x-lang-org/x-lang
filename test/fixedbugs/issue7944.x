// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 7944:
// Liveness bitmaps said b was live at call to g,
// but no one told the register optimizer.

// X 0.0.1 — test/fixedbugs/issue7944.x
module main

import runtime

function f(mutable b: [byte]) {
    while b.length() > 0 {
        let mutable n = b.length()
        n = f1(n)
        f2(b[n..])
        b = b[n..]
    }
    g()
}

function f1(n: integer) -> integer {
    runtime::gc()
    return n
}

function f2(b: [byte]) {
    runtime::gc()
}

function g() {
    runtime::gc()
}

function main() {
    f(([byte])::with_length(100))
}
