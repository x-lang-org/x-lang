// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 51101: on RISCV64, difference of two pointers
// was marked as pointer and crashes GC.

// X 0.0.1 — test/fixedbugs/issue51101.x
module main

let mutable a: integer

let mutable b: integer

function main() {
    f(&b, &a)
}

//x:noinline
export function f(a: &integer, b: &integer) -> boolean {
    let x = a == b
    g(x)
    let y = a != b
    return y
}

//x:noinline
export function g(_: boolean) {
    grow(([integer; 1000]) { 20 })
}

function grow(mutable x: [integer; 1000]) {
    if x[0] != 0 {
        x[0] -= 1
        grow(x)
    }
}
