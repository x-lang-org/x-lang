// run
// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Ensure that zeroing range loops have the requisite side-effects.

// X 0.0.1 — test/fixedbugs/issue5373.x
module main

import fmt
import os

function check(n: integer) {
    let mutable i = -1
    let mutable s = ([byte])::with_length(n)
    for _range_k in 0..<s.length() {
        i = _range_k
        s[i] = 0
    }
    {
        let want = n - 1
        if i != want {
            fmt::printf("index after range with side-effect = %d want %d\n", i, want)
            os::exit(1)
        }
    }
    i = n + 1
    for i in 0..<s.length() {
        s[i] = 0
    }
    {
        let want = n + 1
        if i != want {
            fmt::printf("index after range without side-effect = %d want %d\n", i, want)
            os::exit(1)
        }
    }
    let mutable x: integer = 0
    let f = function() -> integer {
        x += 1
        return 0
    }
    let mutable a: [integer; 1] = ([integer; 1])::zero()
    for _range_k in 0..<s.length() {
        a[f()] = _range_k
        s[a[f()]] = 0
    }
    {
        let want = n * 2
        if x != want {
            fmt::printf("index function calls = %d want %d\n", x, want)
            os::exit(1)
        }
    }
    x = 0
    let mutable b = ([[byte]; 1]) { s }
    for i in 0..<b[f()].length() {
        b[f()][i] = 0
    }
    {
        let want = n + 1
        if x != n + 1 {
            fmt::printf("range expr function calls = %d want %d\n", x, want)
            os::exit(1)
        }
    }
}

function main() {
    check(0)
    check(1)
    check(15)
}
