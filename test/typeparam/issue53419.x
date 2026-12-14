// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue53419.x
module main

export struct T1 {}

export struct T2 {}

export struct Both {
    export t1: T1,
    export t2: T2,
}

function (T1).m() {
    panic("FAIL")
}

function (T2).m() {
    panic("FAIL")
}

function (Both).m() {
}

function f<T: interface { private function m() }>(c: T) {
    c.m()
}

function main() {
    let b = Both {}
    b.m()
    f(b)
}
