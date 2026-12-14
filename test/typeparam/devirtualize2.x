// run
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/devirtualize2.x
module main

export struct S {
    x: integer,
}

export function (t: &S).m1() {
}

export function (t: &S).m2() {
}

export interface I {
    function m1()
}

export function f<T: I>(x: T) -> I {
    return x
}

function main() {
    (assert_as<interface { function m2() }>(f(&S {}))).m2()
}
