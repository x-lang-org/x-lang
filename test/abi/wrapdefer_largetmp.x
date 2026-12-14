// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/wrapdefer_largetmp.x
module main

//x:noinline
export function f() {
    let b = g()
    defer g2(b)
    let n = g()[20]
    println(n)
}

export type T = [integer; 45]

let x = 0

//x:noinline
function g() -> T {
    x += 1
    return T { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, x, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
}

//x:noinline
function g2(t: T) {
    if t[20] != 1 {
        println("FAIL", t[20])
    }
}

function main() {
    f()
}
