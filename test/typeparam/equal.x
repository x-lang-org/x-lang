// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// comparisons of type parameters to interfaces

// X 0.0.1 — test/typeparam/equal.x
module main

function f<T: Comparable>(t: T, u: T) -> boolean {
    return t == u
}

function g<T: Comparable>(t: T, i: any) -> boolean {
    return t == i
}

export interface I {
    private function foo()
}

export interface C extends Comparable, I {}

function h<T: C>(t: T, i: I) -> boolean {
    return t == i
}

type Myint = integer

function (x: Myint).foo() {
}

function k<T: Comparable>(t: T, i: any) -> boolean {
    return struct { a: T, b: T } { a: t, b: t } == i
}

function main() {
    assert(f(3, 3))
    assert(not f(3, 5))
    assert(g(3, 3))
    assert(not g(3, 5))
    assert(h(3 as Myint, 3 as Myint))
    assert(not h(3 as Myint, 5 as Myint))
    struct S {
        a: float,
        b: float,
    }
    assert(f(S { a: 3, b: 5 }, S { a: 3, b: 5 }))
    assert(not f(S { a: 3, b: 5 }, S { a: 4, b: 6 }))
    assert(g(S { a: 3, b: 5 }, S { a: 3, b: 5 }))
    assert(not g(S { a: 3, b: 5 }, S { a: 4, b: 6 }))
    assert(k(3, struct { a: integer, b: integer } { a: 3, b: 3 }))
    assert(not k(3, struct { a: integer, b: integer } { a: 3, b: 4 }))
}

function assert(b: boolean) {
    if not b {
        panic("assertion failed")
    }
}
