// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue54348.x
module main

function main() {
    f<T<integer>>()
}

export function f<X: interface { function m() }>() {
    let x: X = X::zero()
    x.m()
}

export struct T<X> {
    export e: E,
}

export function (self_recv: T<X>).m() {
    self_recv.e.m()
}

export struct E {}

export function (h: E).m() {
}
