// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/cmd/cgo/internal/test/sigprocmask.go
module cgotest

import "C" as c
import os
import os.signal
import syscall
import testing

let mutable blocked: boolean = false

//export IntoGoAndBack
export function into_go_and_back() {
    signal::notify(Channel<os::Signal>::new(), syscall::SIGIO)
    blocked = c::check_blocked() != 0
}

function test_sigprocmask(mutable t: &testing::T) {
    {
        let r = c::run_sig_thread()
        if r != 0 {
            t.common.errorf("pthread_create/pthread_join failed: %d", r)
        }
    }
    if not blocked {
        t.common.error("Go runtime unblocked SIGIO")
    }
}
