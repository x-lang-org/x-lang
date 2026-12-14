// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec_test.go
module os_test

import internal.testenv
import os
import os.signal
import runtime
import syscall
import testing
import time
import unsafe as _

//go:linkname test_process_literal os.TestProcessLiteral
export function test_process_literal(mutable t: &testing::T) {
    if runtime::GOOS == "windows" {
        t.skip("Process literals do not work on Windows. FindProcess/etc must initialize the process handle")
    }
    if runtime::GOARCH == "wasm" {
        t.skip("Signals send + notify not fully supported om wasm port")
    }
    let c = Channel<os::Signal>::new(1)
    signal::notify(c, os::interrupt)
    defer signal::stop(c)
    let mutable p = &os::Process { pid: os::getpid() }
    {
        let err = p.signal(os::interrupt)
        if err != nil {
            t.fatalf("Signal got err %v, want nil", err)
        }
    }
    wait race {
        time::after(1 * time::SECOND).receive() => {
            t.error("timeout waiting for signal")
        }
        c.receive() => {
        }
    }
}

//go:linkname test_process_release_twice os.TestProcessReleaseTwice
export function test_process_release_twice(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let (mutable r, mutable w, mutable err) = os::pipe()
    if err != nil {
        t.fatalf("Pipe() got err %v, want nil", err)
    }
    defer r.close()
    defer w.close()
    let mutable p: &os::Process = nil
    (p, err) = os::start_process(testenv::go_tool_path(t), ["go"], &os::ProcAttr { files: [r, w, w] })
    if err != nil {
        t.fatalf("starting test process: %v", err)
    }
    {
        let err = p.release()
        if err != nil {
            t.fatalf("first Release: got err %v, want nil", err)
        }
    }
    err = p.release()
    let mutable want: Error = nil
    if runtime::GOOS == "windows" {
        want = syscall::EINVAL
    }
    if err != want {
        t.fatalf("second Release: got err %v, want %v", err, want)
    }
}
