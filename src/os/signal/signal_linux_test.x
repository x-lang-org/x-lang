// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux

// Translated from go1.27.5 src/os/signal/signal_linux_test.go
module signal

import os
import syscall
import testing
import time
import unsafe as _

const PR_SET_KEEP_CAPS = 8

//go:linkname test_all_threads_syscall_signals os/signal.TestAllThreadsSyscallSignals
// This test validates that syscall.AllThreadsSyscall() can reliably
// reach all 'm' (threads) of the nocgo runtime even when one thread
// is blocked waiting to receive signals from the kernel. This monitors
// for a regression vs. the fix for #43149.
export function test_all_threads_syscall_signals(mutable t: &testing::T) {
    {
        let (_, _, err) = syscall::all_threads_syscall(syscall::SYS_PRCTL, PR_SET_KEEP_CAPS, 0, 0)
        if err == syscall::ENOTSUP {
            t.skip("AllThreadsSyscall disabled with cgo")
        }
    }
    let sig = Channel<os::Signal>::new(1)
    notify(sig, os::interrupt)
    {
        let mutable i = 0
        while i <= 100 {
            {
                let (_, _, errno) = syscall::all_threads_syscall(syscall::SYS_PRCTL, PR_SET_KEEP_CAPS, (i & 1) as uintptr, 0)
                if errno != 0 {
                    t.fatalf("[%d] failed to set KEEP_CAPS=%d: %v", i, i & 1, errno)
                }
            }
            i += 1
        }
    }
    wait race {
        time::after(10 * time::MILLISECOND).receive() => {
        }
        sig.receive() => {
            t.fatal("unexpected signal")
        }
    }
    stop(sig)
}
