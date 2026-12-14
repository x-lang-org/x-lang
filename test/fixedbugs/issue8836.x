// errorcheck
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Checking that line number is correct in error message.

// X 0.0.1 — test/fixedbugs/issue8836.x
module main

export type Cint = integer

extern function foobar(_: &Cint, _: Cint, _: Cint, _: &Cint)

function main() {
    let mutable a = 1 as Cint
    foobar(&a, 0, 0, 42)
}
