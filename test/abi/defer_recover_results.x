// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that when a function recovers from a panic, it
// returns the correct results to the caller (in particular,
// setting the result registers correctly).

// X 0.0.1 — test/abi/defer_recover_results.x
module main

export struct S {
    x: uint8,
    y: uint16,
    z: uint32,
    w: float,
}

let a0 = 10

let b0 = "hello"

let c0 = S { x: 1, y: 2, z: 3, w: 4 }

let d0 = ([integer; 2]) { 111, 222 }

//x:noinline
//x:registerparams
export function f() -> (integer, string, integer, S, [integer; 2]) {
    let mutable a: integer = 0
    let mutable b: string = ""
    let mutable c = S {}
    let mutable d: [integer; 2] = ([integer; 2])::zero()
    (a, b, c, d) = (a0, b0, c0, d0)
    defer function() {
        recover()
    }()
    panic("XXX")
    return (a, b, 0, c, d)
}

function main() {
    let (a1, b1, zero, c1, d1) = f()
    if a1 != a0 or b1 != b0 or c1 != c0 or d1 != d0 or zero != 0 {
        panic("FAIL")
    }
}
