// errorcheck
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that follow-on errors due to conflicting
// struct field and method names are suppressed.

// X 0.0.1 — test/fixedbugs/issue28268.x
module p

export struct T {
    a: integer,
    b: integer,
    c: integer,
    export e: E,
}

export struct E {}

function (T).b() {
}

export function (&T).e_inner() {
}

function _() {
    let mutable x = T {}
    _ = x.a
    _ = x.b
    x.b()
    _ = x.c
    _ = x.e_inner
    x.e_inner()
}
