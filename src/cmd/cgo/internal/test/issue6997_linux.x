// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !android
// Test that pthread_cancel works as expected
// (NPTL uses SIGRTMIN to implement thread cancellation)
// See https://golang.org/issue/6997

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue6997_linux.go
module cgotest

import "C" as c
import testing
import time

function test6997(mutable t: &testing::T) {
    let mutable r = c::start_thread()
    if r != 0 {
        t.common.error("pthread_create failed")
    }
    let c = Channel<c::Int>::new()
    concurrently { function() {
        time::sleep(500 * time::MILLISECOND)
        c.send(c::cancel_thread())
    }() }
    wait race {
        r = c.receive() => {
            if r == 0 {
                t.common.error("pthread finished but wasn't canceled??")
            }
        }
        time::after(30 * time::SECOND).receive() => {
            t.common.error("hung in pthread_cancel/pthread_join")
        }
    }
}
