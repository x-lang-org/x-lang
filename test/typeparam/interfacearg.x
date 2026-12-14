// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/interfacearg.x
module main

export interface I {}

struct S<T> {
    x: &T,
}

// f is a non-generic function, but has a type _S`I` which is instantiated from a
// generic type. Test that _S`I` is successfully exported.
export function f() {
    let v = S<I> {}
    if v.x != nil {
        panic(v)
    }
}

// Testing the various combinations of method expressions.
export struct S1 {}

export function (&S1).m() {
}

export struct S2 {}

export function (S2).m() {
}

function f1<T: interface { function m() }>(t: T) {
    _ = T::m
}

export function f2() {
    f1(&S1 {})
    f1(S2 {})
    f1(&S2 {})
}

function main() {
    f()
    f2()
}
