// compile -p=main
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue46386.x
module main

export interface I {
    function m() -> any
}

export struct S1 {}

export function (S1).m() -> any {
    return nil
}

export interface EI {}

export struct S {}

export function (S).m(as: interface { I }) {
}

function f() -> interface { EI } {
    return &S1 {}
}

function main() {
    let i: interface { I } = nil
    (&S {}).m(i)
}
