// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug117.x
module main

export struct S {
    a: integer,
}

export type PS = &S

function (p: &S).get() -> integer {
    return p.a
}

function fn(p: PS) -> integer {
    return p.get()
}

function main() {
    let mutable s = S { a: 1 }
    if s.get() != 1 {
        panic("fail")
    }
}
