// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug099.x
module main

// Interface
export interface I {
    function f() -> integer
}

// Implements interface
export struct S {}

export function (s: &S).f() -> integer {
    return 1
}

// Allocates S but returns I
// Arg is unused but important:
// if you take it out (and the 0s below)
// then the bug goes away.
export function new_i(i: integer) -> I {
    return &S {}
}

// Uses interface method.
export function use(x: I) {
    x.f()
}

function main() {
    let i = new_i(0)
    use(i)
    use(new_i(0))
}
