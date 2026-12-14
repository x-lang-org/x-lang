// run
// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/bug194.x
module main

let v1 = 1 as T1

let v2 = T2 { f: 2 }

let v3 = [3, 4]

let v4 = T4 { 5, 6 }

let v5 = { 0: 7, 1: 8 }

let v6 = T2 { f: 9 }

let v7 = T4 { 10, 0 }

let v8 = { F: 11 }

let mutable pf: (T1) -> unit

function main() {
    if v1 != 1 or v2.f != 2 or v3[0] != 3 or v3[1] != 4 or v4[0] != 5 or v4[1] != 6 or v5[0] != 7 or v5[1] != 8 or v6.f != 9 or v7[0] != 10 or v8[0] != 11 {
        panic("fail")
    }
}

export type T1 = integer

export struct T2 {
    f: integer,
}

export type T3 = [integer]

export type T4 = [integer; 2]

export type T5 = {integer: integer}

const F = 0
