// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that method redeclarations are caught by the compiler.
// Does not compile.

// X 0.0.1 — test/method1.x
module main

export struct T {}

export extern function (t: &T).m(_: integer, _: string)

export function (t: &T).m(_: integer, _: float) {
}

export extern function (t: T).h()

export function (t: &T).h() {
}

extern function f(_: integer, _: string)

function f(_: integer, _: float) {
}

extern function g(a: integer, b: string)

extern function g(a: integer, c: string)
