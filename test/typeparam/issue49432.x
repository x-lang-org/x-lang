// compile
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue49432.x
module main

export type Handler = ([any]) -> unit

export struct Foo<T> {}

export function (b: &Foo<T>).bar(in: [any]...) {
}

export function (b: &Foo<T>).init() {
    _ = b.bar as Handler
}

function main() {
    let mutable c = &Foo<integer> {}
    c.init()
}
