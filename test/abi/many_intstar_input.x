// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/many_intstar_input.x
module main

import fmt

let sink: integer = 3

//x:registerparams
//x:noinline
export function f(a: &integer, b: &integer, c: &integer, d: &integer, e: &integer, f: &integer) {
    g(f, e, d, c, b, a)
    sink += *a
}

//x:registerparams
//x:noinline
export function g(mutable a: &integer, mutable b: &integer, mutable c: &integer, mutable d: &integer, mutable e: &integer, mutable f: &integer) {
    let mutable scratch: [integer; 1000 * 100] = ([integer; 100000])::zero()
    scratch[*a] = *f
    fmt::println(*a, *b, *c, *d, *e, *f)
    sink = scratch[*b + 1]
    (*f, *a) = (*a, *f)
    (*e, *b) = (*b, *e)
    (*d, *c) = (*c, *d)
}

function main() {
    let mutable a = 1
    let mutable b = 2
    let mutable c = 3
    let mutable d = 4
    let mutable e = 5
    let mutable f_1 = 6
    f(&a, &b, &c, &d, &e, &f_1)
    fmt::println(a, b, c, d, e, f_1)
    fmt::println(sink)
}
