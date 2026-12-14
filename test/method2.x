// errorcheck
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that pointers and interface types cannot be method receivers.
// Does not compile.

// X 0.0.1 — test/method2.x
module main

export struct T {
    a: integer,
}

export type P = &T

export type P1 = &T

function (p: P).val() -> integer {
    return 1
}

function (p: &P1).val() -> integer {
    return 1
}

export interface I {}

export interface I1 {}

function (p: I).val() -> integer {
    return 1
}

function (p: &I1).val() -> integer {
    return 1
}

export interface Val {
    private function val() -> integer
}

let mutable v: Val

let pv = &v

function (t: &T).g() -> integer {
    return t.a
}
