// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test typed integer constants.

// X 0.0.1 — test/const3.x
module main

import fmt

export type T = integer

export function (t: T).string() -> string {
    return fmt::sprintf("T%d", t as integer)
}

export const A: T = 2

export const B: T = 4

export const C: T = 16

export const D: T = 256

export const E: T = 65536

function main() {
    let s = fmt::sprintf("%v %v %v %v %v", A, B, C, D, E)
    if s != "T2 T4 T16 T256 T65536" {
        println("type info didn't propagate in const: got", s)
        panic("fail")
    }
    let x = 5 as uint
    let y = ((1 as uint64) << x) as float
    if y != 32 {
        println("wrong y", y)
        panic("fail")
    }
}
