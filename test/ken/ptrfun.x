// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test method invocation with pointer receivers and function-valued fields.

// X 0.0.1 — test/ken/ptrfun.x
module main

export struct C {
    a: integer,
    x: (&C) -> integer,
}

function (this: &C).f() -> integer {
    return this.a
}

function main() {
    let mutable v: integer = 0
    let mutable c: &C = nil
    c = &C {}
    c.a = 6
    c.x = g
    v = g(c)
    if v != 6 {
        panic(v)
    }
    v = c.x(c)
    if v != 6 {
        panic(v)
    }
    v = c.f()
    if v != 6 {
        panic(v)
    }
}

function g(p: &C) -> integer {
    let mutable v: integer = 0
    v = p.a
    if v != 6 {
        panic(v)
    }
    return p.a
}
