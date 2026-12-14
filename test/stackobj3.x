// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This test makes sure that ambiguously live arguments work correctly.

// X 0.0.1 — test/stackobj3.x
module main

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

let mutable null: StkObj

let mutable sink: &HeapObj

//x:noinline
function use(p: &StkObj) {
}

//x:noinline
function f(mutable s: StkObj, b: boolean) {
    let mutable p: &StkObj = nil
    if b {
        p = &s
    } else {
        p = &null
    }
    use(p)
    gc()
    sink = p.h
    gc()
    sink = nil
    gc()
}

function f_true() {
    let mutable s = StkObj {}
    s.h = &HeapObj::zero()
    c = -1
    n = 0
    runtime::set_finalizer(s.h, function(h: &HeapObj) {
        c = n
    })
    f(s, true)
    if c != 2 {
        panic("bad liveness")
    }
}

function f_false() {
    let mutable s = StkObj {}
    s.h = &HeapObj::zero()
    c = -1
    n = 0
    runtime::set_finalizer(s.h, function(h: &HeapObj) {
        c = n
    })
    f(s, false)
    if c != 0 {
        panic("bad liveness")
    }
}

function main() {
    f_true()
    f_false()
}
