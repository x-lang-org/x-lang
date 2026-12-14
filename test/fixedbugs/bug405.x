// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test using _ receiver.  Failed with gccgo.

// X 0.0.1 — test/fixedbugs/bug405.x
module main

export struct S {}

export function (S).f(i: integer) -> integer {
    return i
}

function main() {
    let s = S {}
    const C = 123
    let i = s.f(C)
    if i != C {
        panic(i)
    }
}
