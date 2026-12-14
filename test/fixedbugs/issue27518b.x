// run
// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue27518b.x
module main

import runtime

let mutable finalized: boolean

let mutable err: string

export type HeapObj = [int64; 8]

const FILLER: int64 = 0x123456789abcdef0

function (mutable h: &HeapObj).init() {
    {
        let mutable i = 0
        while i < (*h).length() {
            h[i] = FILLER
            i += 1
        }
    }
}

function (h: &HeapObj).check() {
    {
        let mutable i = 0
        while i < (*h).length() {
            if h[i] != FILLER {
                err = "filler overwritten"
            }
            i += 1
        }
    }
}

export struct StackObj {
    h: &HeapObj,
}

function gc(should_finalize: boolean) {
    runtime::gc()
    runtime::gc()
    runtime::gc()
    if should_finalize != finalized {
        err = "heap object finalized at the wrong time"
    }
}

function main() {
    let mutable s = StackObj {}
    s.h = &HeapObj::zero()
    s.h.init()
    runtime::set_finalizer(s.h, function(h: &HeapObj) {
        finalized = true
    })
    gc(false)
    let mutable h = g(&s)
    gc(false)
    h.check()
    gc(true)
    if err != "" {
        panic(err)
    }
}

function g(p: &StackObj) -> &HeapObj {
    let mutable v: &HeapObj = nil
    gc(false)
    v = p.h
    gc(false)
    defer function() {
        gc(false)
        recover()
        gc(false)
    }()
    *(nil as &integer) = 0
    return v
}
