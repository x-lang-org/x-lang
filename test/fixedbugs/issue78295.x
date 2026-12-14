// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue78295.x
module main

export type B = &struct { export a: A }

export interface A {
    private function m(_: B)
}

struct S {}

function (S).m(b: B) {
}

function main() {
    let mutable b: B = &struct { export a: A } {}
    b.a = S {}
    (*b).a.m(b)
}
