// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/more_intstar_input.x
module main

let mutable sink: integer

//x:registerparams
//x:noinline
export function f(a: &integer, b: &integer, c: &integer, d: &integer, e: &integer, f: &integer, g_1: &integer, h: &integer, i: &integer, j: &integer, k: &integer, l: &integer, m: &integer) {
    g(m, l, k, j, i, h, g_1, f, e, d, c, b, a)
    sink = *a + *m
}

//x:registerparams
//x:noinline
export function g(a: &integer, b: &integer, c: &integer, d: &integer, e: &integer, f: &integer, g: &integer, h: &integer, i: &integer, j: &integer, k: &integer, l: &integer, m: &integer) {
    let mutable scratch: [integer; 1000 * 100] = ([integer; 100000])::zero()
    let i_1 = *c - *e - *l
    scratch[i_1] = *d
    println("Got this far!")
    sink += scratch[0]
}

function main() {
    let mutable a = 1
    let mutable b = 2
    let mutable c = 3
    let mutable d = 4
    let mutable e = 5
    let mutable f_1 = 6
    let mutable g = 7
    let mutable h = 8
    let mutable i = 9
    let mutable j = 10
    let mutable k = 11
    let mutable l = 12
    let mutable m = 13
    f(&a, &b, &c, &d, &e, &f_1, &g, &h, &i, &j, &k, &l, &m)
    println("Sink =", sink - 7)
}
