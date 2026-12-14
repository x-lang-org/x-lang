// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/crypto/internal/sysrand/rand_linux_test.go
module sysrand_test

import bytes
import crypto.internal.sysrand.internal.seccomp
import internal.syscall.unix
import internal.testenv
import os
import runtime
import syscall
import testing

export function test_no_getrandom(mutable t: &testing::T) {
    if os::getenv("GO_GETRANDOM_DISABLED") == "1" {
        let (_, err) = unix::get_random(([byte])::with_length(16), 0)
        if err != syscall::ENOSYS {
            t.common.errorf("GetRandom returned %v, want ENOSYS", err)
        } else {
            t.common.log("GetRandom returned ENOSYS as expected")
        }
        return
    }
    if testing::short() {
        t.common.skip("skipping test in short mode")
    }
    testenv::must_have_exec(t)
    let done = Channel<struct {}>::new()
    concurrently { function() {
        defer done.close()
        runtime::lock_os_thread()
        {
            let err = seccomp::disable_getrandom()
            if err != nil {
                t.common.errorf("failed to disable getrandom: %v", err)
                return
            }
        }
        let mutable cmd = testenv::command(t, testenv::executable(t), "-test.v")
        cmd.env = os::environ().appending("GO_GETRANDOM_DISABLED=1")
        let (out, err) = cmd.combined_output()
        t.common.logf("running with GO_GETRANDOM_DISABLED=1:\n%s", out)
        if err != nil {
            t.common.errorf("subprocess failed: %v", err)
            return
        }
        if not bytes::contains(out, "GetRandom returned ENOSYS" as [byte]) {
            t.common.errorf("subprocess did not disable getrandom")
        }
        if not bytes::contains(out, "TestRead" as [byte]) {
            t.common.errorf("subprocess did not run TestRead")
        }
    }() }
    done.receive()
}
