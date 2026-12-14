// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue49512.x
module main

export struct S {
    m1_called: boolean,
    m2_called: boolean,
}

export function (mutable s: &S).m1(_: integer) -> (integer, integer) {
    s.m1_called = true
    return (0, 0)
}

export function (mutable s: &S).m2(_: integer) -> (integer, integer) {
    s.m2_called = true
    return (0, 0)
}

export struct C {
    calls: [(integer) -> (integer, integer)],
}

function make_c() -> Funcs {
    return &C {}
}

export function (mutable c: &C).add(fn: (integer) -> (integer, integer)) -> Funcs {
    c.calls = c.calls.appending(fn)
    return c
}

export function (c: &C).call() {
    for fn in c.calls {
        fn(0)
    }
}

export interface Funcs {
    function add(_: (integer) -> (integer, integer)) -> Funcs
    function call()
}

function main() {
    let s = &S {}
    let c = make_c().add(s.m1).add(s.m2)
    c.call()
    if not s.m1_called or not s.m2_called {
        panic("missed method call")
    }
}
