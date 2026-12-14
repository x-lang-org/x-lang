// run
// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 3835: 8g tries to optimize arithmetic involving integer
// constants, but can run out of registers in the process.

// X 0.0.1 — test/fixedbugs/bug452.x
module main

let mutable a_inner: integer

let mutable b_inner: integer

let mutable c_inner: integer

let mutable d_inner: integer

let mutable e_inner: integer

let mutable f_inner: integer

let mutable g_inner: integer

let mutable h: integer

let mutable i: integer

let mutable j: integer

let mutable k: integer

let mutable l: integer

let mutable m: integer

let mutable n: integer

let mutable o: integer

let mutable p: integer

let mutable q: integer

let mutable r: integer

let mutable s: integer

let mutable t: integer

let mutable u: integer

let mutable v: integer

let mutable w: integer

let mutable x: integer

let mutable y: integer

let mutable z: integer

export let mutable a: integer

export let mutable b: integer

export let mutable c: integer

export let mutable d: integer

export let mutable e: integer

export let mutable f: integer

export let mutable g: integer

function foo() -> integer {
    return a_inner + 1 + b_inner + 2 + c_inner + 3 + d_inner + 4 + e_inner + 5 + f_inner + 6 + g_inner + 7 + h + 8 + i + 9 + j + 10 + k + 1 + l + 2 + m + 3 + n + 4 + o + 5 + p + 6 + q + 7 + r + 8 + s + 9 + t + 10 + u + 1 + v + 2 + w + 3 + x + 4 + y + 5 + z + 6 + a + 7 + b + 8 + c + 9 + d + 10 + e + 1 + f + 2 + g + 3
}

function bar() -> int8 {
    let w: int16 = 0
    let x: int32 = 0
    let y: int32 = 0
    let z: int32 = 0
    return ((w + ((x + 3) as int16) + 3) as int8) * ((y + 3 + z * 3) as int8)
}

function main() {
    if foo() == 0 {
        panic("foo")
    }
    if bar() == 0 {
        panic("bar")
    }
}
