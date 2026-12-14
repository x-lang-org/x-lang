// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8385: provide a more descriptive error when a method expression
// is called without a receiver.

// X 0.0.1 — test/fixedbugs/issue8385.x
module main

export interface Fooer {
    function foo(i: integer, j: integer)
}

function f(x: integer) {
}

export interface I {
    function m(_: integer)
}

export struct T {}

export function (t: T).m(x: integer) {
}

extern function g() -> (integer) -> unit

function main() {
    Fooer::foo(5, 6)
    let i: I = nil
    let t: &T = nil
    g()()
    f()
    i.m()
    I::m()
    t.m()
    T::m()
    (&T)::m()
}
