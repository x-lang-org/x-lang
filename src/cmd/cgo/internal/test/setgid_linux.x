// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Test that setgid does not hang on Linux.
// See https://golang.org/issue/3871 for details.

// Translated from go1.27.5 src/cmd/cgo/internal/test/setgid_linux.go
module cgotest

import "C" as c
import os
import os.signal
import syscall
import testing
import time

function run_test_setgid() -> boolean {
    let c = Channel<boolean>::new()
    concurrently { function() {
        c::setgid(0)
        c.send(true)
    }() }
    wait race {
        c.receive() => {
            return true
        }
        time::after(5 * time::SECOND).receive() => {
            return false
        }
    }
}

function test_setgid(mutable t: &testing::T) {
    if not run_test_setgid() {
        t.common.error("setgid hung")
    }
    signal::notify(Channel<os::Signal>::new(1), syscall::SIGINT)
    if not run_test_setgid() {
        t.common.error("setgid hung after signal.Notify")
    }
}
