// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49049.x
module main

export interface A<T> {
    private function m()
}

export struct Z {
    a: integer,
    b: integer,
}

function (z: &Z).m() {
}

function test<T>() {
    let a: A<T> = &Z {}
    let f = a.m
    f()
}

function main() {
    test<string>()
}
