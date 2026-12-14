// compile
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue53406.x
module main

function main() {
    f<integer>()
}

function f<T1>() {
    let x = Outer<T1, integer> {}
    x.inner.m()
}

export struct Outer<T1, T2> {
    export inner: Inner<T2>,
}

export function (self_recv: Outer<T1, T2>).m() {
    self_recv.inner.m()
}

export type Inner<_> = integer

export function (Inner<_>).m() {
}
