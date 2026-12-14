// run
// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 8155.
// Alignment of stack prologue zeroing was wrong on 64-bit Native Client
// (because of 32-bit pointers).

// X 0.0.1 — test/fixedbugs/issue8155.x
module main

import runtime

function bad(b: boolean) -> uintptr {
    let mutable p: &&integer = nil
    let mutable x1: uintptr = 0
    x1 = 1
    if b {
        let mutable x: [&integer; 11] = ([&integer; 11])::zero()
        p = &x[0]
    }
    if b {
        let mutable x: [&integer; 1] = ([&integer; 1])::zero()
        p = &x[0]
    }
    runtime::gc()
    if p != nil {
        x1 = (**p) as uintptr
    }
    return x1
}

function poison() -> uintptr {
    runtime::gc()
    let mutable x: [uintptr; 20] = ([uintptr; 20])::zero()
    let mutable s: uintptr = 0
    for i in 0..<x.length() {
        x[i] = (i + 1) as uintptr
        s += x[i]
    }
    return s
}

function main() {
    poison()
    bad(false)
}
