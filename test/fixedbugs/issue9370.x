// errorcheck
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Verify that concrete/interface comparisons are
// typechecked correctly by the compiler.

// X 0.0.1 — test/fixedbugs/issue9370.x
module main

export interface I {
    function method()
}

export type C = integer

export function (C).method() {
}

export type G = () -> unit

export function (G).method() {
}

let mutable e: any

let mutable i: I

let mutable c: C

let mutable n: integer

let mutable f: () -> unit

let mutable g: G
