// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// A generated method with a return value large enough to be
// initialized by duffzero is not a leaf method, which violated
// assumptions made by cmd/internal/obj/ppc64.

// X 0.0.1 — test/fixedbugs/issue12108.x
module main

export const N = 9

export struct Base {}

export function (b: &Base).method() -> [uintptr; N] {
    let x: [uintptr; N] = ([uintptr; 9])::zero()
    return x
}

export struct Super {
    export base: Base,
}

export function (self_recv: &Super).method() -> [uintptr; 9] {
    return self_recv.base.method()
}

export interface T {
    function method() -> [uintptr; N]
}

function f(q: T) {
    q.method()
}

function main() {
    let mutable s = Super {}
    f(&s)
}
