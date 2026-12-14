// errorcheck -0 -m -l
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test escape analysis for self assignments.

// X 0.0.1 — test/escape_selfassign.x
module escape

export struct S {
    i: integer,
    pi: &integer,
}

let mutable sink: S

function f(mutable p: &S) {
    p.pi = &p.i
    sink = *p
}

// BAD: "leaking param: p" is too conservative
function g(mutable p: &S) {
    p.pi = &p.i
}

function h() {
    let mutable s = S {}
    g(&s)
    sink = s
}
