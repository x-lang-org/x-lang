// run
// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 50671: sign extension eliminated incorrectly on MIPS64.

// X 0.0.1 — test/fixedbugs/issue50671.x
module main

//x:noinline
export function f(x: int32) -> (float, int64) {
    let a = x as float
    let b = x as int64
    return (a, b)
}

let mutable a: float

let mutable b: float

let mutable c: float

// Poison some floating point registers with non-zero high bits.
//x:noinline
function poison(x: float) {
    a = x - 123.45
    b = a * 1.2
    c = b + 3.4
}

function main() {
    poison(333.3)
    let (_, b) = f(123)
    if b != 123 {
        panic("FAIL")
    }
}
