// run
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue18808.x
module main

const LIM = 0x80000000

//x:noinline
function eq(x: uint32) {
    if x == LIM {
        return
    }
    panic("x == lim returned false")
}

//x:noinline
function neq(x: uint32) {
    if x != LIM {
        panic("x != lim returned true")
    }
}

//x:noinline
function gt(x: uint32) {
    if x > LIM {
        return
    }
    panic("x > lim returned false")
}

//x:noinline
function gte(x: uint32) {
    if x >= LIM {
        return
    }
    panic("x >= lim returned false")
}

//x:noinline
function lt(x: uint32) {
    if x < LIM {
        panic("x < lim returned true")
    }
}

//x:noinline
function lte(x: uint32) {
    if x <= LIM {
        panic("x <= lim returned true")
    }
}

function main() {
    eq(LIM)
    neq(LIM)
    gt(LIM + 1)
    gte(LIM + 1)
    lt(LIM + 1)
    lte(LIM + 1)
}
