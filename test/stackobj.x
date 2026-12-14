// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/stackobj.x
module main

import fmt
import runtime

export type HeapObj = [int64; 8]

export struct StkObj {
    h: &HeapObj,
}

let mutable n: integer

let c: integer = -1

function gc() {
    runtime::gc()
    runtime::gc()
    runtime::gc()
    n += 1
}

function main() {
    f()
    gc()
    if c < 0 {
        panic("heap object never collected")
    }
    if c != 1 {
        panic(fmt::sprintf("expected collection at phase 1, got phase %d", c))
    }
}

function f() {
    let mutable s = StkObj {}
    s.h = &HeapObj::zero()
    runtime::set_finalizer(s.h, function(h: &HeapObj) {
        c = n
    })
    g(&s)
    gc()
}

function g(s: &StkObj) {
    gc()
    runtime::keep_alive(s)
    gc()
}
