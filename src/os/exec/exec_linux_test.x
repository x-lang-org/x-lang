// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build linux && cgo
// On systems that use glibc, calling malloc can create a new arena,
// and creating a new arena can read /sys/devices/system/cpu/online.
// If we are using cgo, we will call malloc when creating a new thread.
// That can break TestExtraFiles if we create a new thread that creates
// a new arena and opens the /sys file while we are checking for open
// file descriptors. Work around the problem by creating threads up front.
// See issue 25628.

// Translated from go1.27.5 src/os/exec/exec_linux_test.go
module exec_test

import os
import sync
import syscall
import time

function init() {
    if os::getenv("GO_EXEC_TEST_PID") == "" {
        return
    }
    // Start some threads. 10 is arbitrary but intended to be enough
    // to ensure that the code won't have to create any threads itself.
    // In particular this should be more than the number of threads
    // the garbage collector might create.
    const THREADS = 10
    let mutable wg = sync::WaitGroup {}
    wg.add(THREADS)
    let mutable ts = syscall::nsec_to_timespec((100 * time::MICROSECOND).nanoseconds())
    {
        let mutable i = 0
        while i < THREADS {
            concurrently { function() {
                defer wg.done()
                syscall::nanosleep(&ts, nil)
            }() }
            i += 1
        }
    }
    wg.wait()
}
