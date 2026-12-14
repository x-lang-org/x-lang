// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/many_int_input.x
module main

import fmt

//x:registerparams
//x:noinline
export function f(a: int64, b: int64, c: int64, d: int64, e: int64, f: int64, g_1: int64, h: int64, i: int64, j: int64, k: int64, l: int64, m: int64, n: int64, o: int64, p: int64, q: int64, r: int64, s: int64, t: int64, u: int64, v: int64, w: int64, x: int64, y: int64, z: int64) {
    g(z, y, x, w, v, u, t, s, r, q, p, o, n, m, l, k, j, i, h, g_1, f, e, d, c, b, a)
}

//x:registerparams
//x:noinline
export function g(a: int64, b: int64, c: int64, d: int64, e: int64, f: int64, g: int64, h: int64, i: int64, j: int64, k: int64, l: int64, m: int64, n: int64, o: int64, p: int64, q: int64, r: int64, s: int64, t: int64, u: int64, v: int64, w: int64, x: int64, y: int64, z: int64) {
    fmt::println(a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q, r, s, t, u, v, w, x, y, z)
}

function main() {
    f(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26)
}
