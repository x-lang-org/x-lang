// compile
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 4529: escape analysis crashes on "go f(g())"
// when g has multiple returns.

// X 0.0.1 — test/fixedbugs/issue4529.x
module main

export interface M {}

export struct A {
    a: string,
    b: Channel<M>,
}

export function (mutable a: &A).i() -> (Channel<M>, Channel<M>) {
    let mutable b: Channel<M> = nil
    let mutable c: Channel<M> = nil
    (a.b, c) = (Channel<M>::new(), Channel<M>::new())
    b = a.b
    return (b, c)
}

export function init(a: string, mutable b: &A, c: interface { function i() -> (Channel<M>, Channel<M>) }) {
    b.a = a
    concurrently { b.c(c.i()) }
}

function (a: &A).c(b: Channel<M>, _: Channel<M>) {
}
