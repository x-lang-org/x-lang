// run
//x:build !wasm
// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/abi/reg_not_ssa.x
module main

// small enough for registers, too large for SSA
export struct T {
    a: integer,
    b: integer,
    c: integer,
    d: integer,
    e: integer,
}

//x:noinline
export function f() {
    let mutable a = g()
    let b = g()
    h(b, b)
    h(a, g())
    if a.a == 1 {
        a = g()
    }
    h(a, a)
}

//x:noinline
function g() -> T {
    return T { a: 1, b: 2, c: 3, d: 4, e: 5 }
}

//x:noinline
function h(s: T, t: T) {
    if s != t {
        println("NEQ")
    }
}

function main() {
    f()
}
