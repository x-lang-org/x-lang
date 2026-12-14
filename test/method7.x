// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test forms of method expressions T.m where T is
// a literal type.

// X 0.0.1 — test/method7.x
module main

let mutable got: string

let mutable want: string

export interface I {
    private function m()
}

export struct S {}

function (S).m() {
    got += " m()"
}

function (S).m1(s: string) {
    got += " m1(" + s + ")"
}

export type T = integer

function (T).m2() {
    got += " m2()"
}

export struct Outer {
    export inner: &Inner,
}

export function (self_recv: Outer).m() -> string {
    return self_recv.inner.m()
}

export struct Inner {
    s: string,
}

export function (i: Inner).m() -> string {
    return i.s
}

function main() {
    I::m(S {})
    want += " m()"
    S::m1(S {}, "a")
    want += " m1(a)"
    let f = (interface { private function m1(_: string) })::m1
    f(S {}, "b")
    want += " m1(b)"
    (interface { private function m1(_: string) })::m1(S {}, "c")
    want += " m1(c)"
    let x = S {}
    (interface { private function m1(_: string) })::m1(x, "d")
    want += " m1(d)"
    let g = (struct { export t: T })::m2
    g(struct { export t: T } {})
    want += " m2()"
    if got != want {
        panic("got" + got + ", want" + want)
    }
    let h = (&Outer)::m
    let got_1 = h(&Outer { inner: &Inner { s: "hello" } })
    let want_1 = "hello"
    if got_1 != want_1 {
        panic("got " + got_1 + ", want " + want_1)
    }
}
