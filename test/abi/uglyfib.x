// run
//x:build !wasm
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// wasm is excluded because the compiler chatter about register abi pragma ends up
// on stdout, and causes the expected output to not match.

// X 0.0.1 — test/abi/uglyfib.x
module main

import fmt

//x:registerparams
//x:noinline
function f(mutable x: integer, xm1: &integer, xm2: &integer, mutable p: &integer) {
    let mutable y = ([integer; 2]) { x - 4, 0 }
    if x < 2 {
        *p += x
        return
    }
    x -= 3
    g(*xm1, xm2, &x, p)
    h(*xm2, &x, &y[0], p)
}

//x:registerparams
//x:noinline
function g(mutable x: integer, xm1: &integer, xm2: &integer, mutable p: &integer) {
    let mutable y = ([integer; 3]) { x - 4, 0, 0 }
    if x < 2 {
        *p += x
        return
    }
    x -= 3
    k(*xm2, &x, &y[0], p)
    h(*xm1, xm2, &x, p)
}

//x:registerparams
//x:noinline
function h(mutable x: integer, xm1: &integer, xm2: &integer, mutable p: &integer) {
    let mutable y = ([integer; 4]) { x - 4, 0, 0, 0 }
    if x < 2 {
        *p += x
        return
    }
    x -= 3
    k(*xm1, xm2, &x, p)
    f(*xm2, &x, &y[0], p)
}

//x:registerparams
//x:noinline
function k(mutable x: integer, xm1: &integer, xm2: &integer, mutable p: &integer) {
    let mutable y = ([integer; 5]) { x - 4, 0, 0, 0, 0 }
    if x < 2 {
        *p += x
        return
    }
    x -= 3
    f(*xm2, &x, &y[0], p)
    g(*xm1, xm2, &x, p)
}

function main() {
    let x = 40
    let mutable y: integer = 0
    let mutable xm1 = x - 1
    let mutable xm2 = x - 2
    f(x, &xm1, &xm2, &y)
    fmt::printf("Fib(%d)=%d\n", x, y)
}
