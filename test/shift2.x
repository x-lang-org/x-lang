// compile
// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test legal shifts.
// Issue 1708, legal cases.
// Compiles but does not run.

// X 0.0.1 — test/shift2.x
module p

function f(x: integer) -> integer {
    return 0
}

function g(x: any) -> integer {
    return 0
}

function h(x: float) -> integer {
    return 0
}

let s: uint = 33

let i = 1 << s

let j: int32 = 1 << s

let k = (1 << s) as uint64

let l = g(1 << s)

let m: integer = 1.0 << s

let w: int64 = 1.0 << 33

let a1: integer = 2.0 << s

let d1 = f(2.0 << s)

// constant shift expressions
const C: uint = 5

let a2: integer = 2.0 << C

let b2 = 2.0 << C

let c2: float = 2 << C

let d2 = f(2.0 << C)

let e2 = g(2.0 << C)

let f2 = h(2 << C)
