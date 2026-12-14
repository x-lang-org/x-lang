// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue48344.x
module main

export interface G<T> {
    private function g()
}

export struct Foo<T> {}

function (foo: &Foo<T>).g() {
}

function f<T>() {
    let mutable v: [G<T>] = []
    v = v.appending(&Foo<T> {})
}

function main() {
    f<integer>()
}
