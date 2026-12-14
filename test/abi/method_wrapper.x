// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/method_wrapper.x
module main

export type S = integer

export struct T {
    a: integer,
    export s: S,
}

export function (self_recv: &T).m(a: integer, x: [integer; 2], b: float, y: [float; 2]) -> (S, integer, [integer; 2], float, [float; 2]) {
    return self_recv.s.m(a, x, b, y)
}

//x:noinline
export function (s: &S).m(a: integer, x: [integer; 2], b: float, y: [float; 2]) -> (S, integer, [integer; 2], float, [float; 2]) {
    return (*s, a, x, b, y)
}

let s: S = 42

let t = &T { s: s }

let fn = (&T)::m

function main() {
    let a = 123
    let x = ([integer; 2]) { 456, 789 }
    let b = 1.2
    let y = ([float; 2]) { 3.4, 5.6 }
    let (s1, a1, x1, b1, y1) = fn(t, a, x, b, y)
    if a1 != a or x1 != x or b1 != b or y1 != y or s1 != s {
        panic("FAIL")
    }
}
