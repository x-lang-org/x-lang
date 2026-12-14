// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/cmd/cgo/internal/test/cgo_thread_lock.go
module cgotest

import "C" as c
import runtime
import testing
import time

//export Gosched
export function gosched() {
    runtime::gosched()
}

function init() {
    test_thread_lock_func = test_thread_lock
}

function test_thread_lock(mutable t: &testing::T) {
    let stop = Channel<integer>::new()
    concurrently { function() {
        loop {
            wait race {
                stop.receive() => {
                    return
                }
                time::after(time::MILLISECOND * 100).receive() => {
                }
            }
        }
    }() }
    defer stop.close()
    {
        let mutable i = 0
        while i < 1000 {
            if not c::ctid() {
                t.common.fatalf("cgo has not locked OS thread")
            }
            i += 1
        }
    }
}
