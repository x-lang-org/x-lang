// errorcheck
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that illegal composite literals are detected.
// Does not compile.

// X 0.0.1 — test/complit1.x
module main

let mutable m: {integer: [integer; 3]}

extern function f() -> [integer; 3]

extern function fp() -> &[integer; 3]

let mutable mp: {integer: &[integer; 3]}

export struct T {
    i: integer,
    f: float,
    s: string,
    next: &T,
}

export type TP = &T

export type Ti = integer

export type M = {T: T}

export struct S {
    s: [&M1; 1],
}

export type M1 = {S: integer}
