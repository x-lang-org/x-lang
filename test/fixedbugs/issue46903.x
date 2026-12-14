// run
//x:build cgo
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46903.x
module main

import runtime.cgo

export struct A {
    export b: B,
    _incomplete: cgo::Incomplete,
}

export function (self_recv: &A).m() -> &B {
    return self_recv.b.m()
}

export struct B {
    x: byte,
}

export interface I {
    function m() -> &B
}

export function (p: &B).m() -> &B {
    return p
}

let mutable a: A

let i: I = &a

function main() {
    let got = i.m()
    let want = &a.b
    if got != want {
        println(got, "!=", want)
        panic("FAIL")
    }
}
