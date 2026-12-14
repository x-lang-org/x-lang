// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug323.x
module main

export struct T {}

export type P = &T

export function (t: &T).meth() {
}

export function (t: T).meth2() {
}

function main() {
    let t = &T {}
    let p = t as P
    p.meth()
    p.meth2()
}
