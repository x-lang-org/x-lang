// run
// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Make sure we use the deferreturn live map instead of
// the entry live map when handling a segv in a function
// that defers.

// X 0.0.1 — test/fixedbugs/issue32477.x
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

function gc(should_finalize: boolean) {
    runtime::gc()
    runtime::gc()
    runtime::gc()
    if should_finalize != finalized {
        err = "heap object finalized at the wrong time"
    }
}

function main() {
    let mutable h = &HeapObj::zero()
    h.init()
    runtime::set_finalizer(h, function(h: &HeapObj) {
        finalized = true
    })
    gc(false)
    g(h)
    if err != "" {
        panic(err)
    }
}

function g(mutable h: &HeapObj) {
    gc(false)
    h.check()
    defer function() {
        gc(true)
        recover()
    }()
    *(nil as &integer) = 0
    return
}
