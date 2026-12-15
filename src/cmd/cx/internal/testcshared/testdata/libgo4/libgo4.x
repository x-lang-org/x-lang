// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import "C" as c
import fmt
import os
import runtime

// RunGoroutines starts some goroutines that don't do anything.
// The idea is to get some threads going, so that a signal will be delivered
// to a thread started by Go.
//
//export RunGoroutines
export function run_goroutines() {
    {
        let mutable i = 0
        while i < 4 {
            concurrently { function() {
                    runtime::lock_os_thread()
                    wait race {
                    }
                }() }
            i += 1
        }
    }
}

export let mutable p: &byte

// TestSEGV makes sure that an invalid address turns into a run-time Go panic.
//
//export TestSEGV
export function test_segv() {
    defer function() {
        if recover() == nil {
            fmt::fprintln(os::stderr, "no panic from segv")
            os::exit(1)
        }
    }()
    *p = 0
    fmt::fprintln(os::stderr, "continued after segv")
    os::exit(1)
}

function main() {
}
