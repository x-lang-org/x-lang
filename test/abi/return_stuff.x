// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/return_stuff.x
module main

import fmt

//x:registerparams
//x:noinline
export function f(a: &integer, b: &integer, c: &integer) -> integer {
    return *a + *b + *c
}

//x:registerparams
//x:noinline
export function h(s: string, t: string) -> string {
    return s + " " + t
}

function main() {
    let mutable a = 1
    let mutable b = 4
    let mutable c = 16
    let x = f(&a, &b, &c)
    fmt::printf("x = %d\n", x)
    let y = h("Hello", "World!")
    fmt::println("len(y) =", y.length())
    fmt::println("y =", y)
}
