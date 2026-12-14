// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/typeparam/issue47775b.x
module main

export struct C<T> {}

function (c: &C<T>).reset() {
}

export function new<T>() {
    let c = &C<T> {}
    i = c.reset
    z(c.reset)
}

let mutable i: any

function z(_: any) {
}

function main() {
    new<integer>()
}
