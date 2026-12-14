// run
// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue80196.x
module main

export type S = [&byte; 5]

//x:noinline
function f() -> S {
    return S::zero()
}

let mutable sink: &S

//x:noinline
function g() -> S {
    let mutable s: S = S::zero()
    sink = &s
    s = f()
    return s
}

function main() {
    for i in 0..<1000000 {
        let s = g()
        if s != S::zero() {
            println(s[0], s[1], s[2], s[3], s[4])
            panic(i)
        }
    }
}
