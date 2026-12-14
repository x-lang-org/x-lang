// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Values smaller than 64-bits were mistakenly always proven to be
// non-negative.
//
// The tests here are marked go:noinline to ensure they're
// independently optimized by SSA.

// X 0.0.1 — test/fixedbugs/issue32560.x
module main

let x: int32 = -1

//x:noinline
function a() {
    if x != -1 {
        panic(1)
    }
    if x > 0 or x != -1 {
        panic(2)
    }
}

//x:noinline
function b() {
    if x != -1 {
        panic(3)
    }
    if x > 0 {
        panic(4)
    }
}

//x:noinline
function c() {
    if x > 0 or x != -1 {
        panic(5)
    }
    if x > 0 or x != -1 {
        panic(6)
    }
}

function main() {
    a()
    b()
    c()
}
