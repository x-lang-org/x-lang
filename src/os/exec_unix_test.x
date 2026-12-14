// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/exec_unix_test.go
module os_test

import errors
import internal.testenv
import math
import os as .
import runtime
import syscall
import testing
import unsafe as _

//go:linkname test_err_process_done os.TestErrProcessDone
export function test_err_process_done(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let (mutable p, err) = start_process(testenv::go_tool_path(t), ["go"], &ProcAttr {})
    if err != nil {
        t.fatalf("starting test process: %v", err)
    }
    p.wait()
    {
        let got = p.signal(kill)
        if got != err_process_done {
            t.errorf("got %v want %v", got, err_process_done)
        }
    }
}

//go:linkname test_process_already_done os.TestProcessAlreadyDone
// Lookup of a process that does not exist at time of lookup.
export function test_process_already_done(mutable t: &testing::T) {
    let mutable pid = math::MAX_INT32
    if runtime::GOOS == "solaris" or runtime::GOOS == "illumos" {
        pid = 30000 - 1
    }
    let (mutable p, err) = find_process(pid)
    if err != nil {
        t.fatalf("FindProcess(math.MaxInt32) got err %v, want nil", err)
    }
    {
        let (ps, err) = p.wait()
        if not errors::is(err, syscall::ECHILD) {
            t.errorf("Wait() got err %v (ps %+v), want %v", err, ps, syscall::ECHILD)
        }
    }
    {
        let err = p.release()
        if err != nil {
            t.errorf("Release() got err %v, want nil", err)
        }
    }
}

//go:linkname test_unix_process_alive os.TestUNIXProcessAlive
export function test_unix_process_alive(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    let (mutable p, mutable err) = start_process(testenv::go_tool_path(t), ["sleep", "1"], &ProcAttr {})
    if err != nil {
        t.skipf("starting test process: %v", err)
    }
    defer p.kill()
    let mutable proc: &os::Process = nil
    (proc, err) = find_process(p.pid)
    if err != nil {
        t.errorf("OS reported error for running process: %v", err)
    }
    err = proc.signal(0 as syscall::Signal)
    if err != nil {
        t.errorf("OS reported error for running process: %v", err)
    }
}

//go:linkname test_process_bad_pid os.TestProcessBadPID
export function test_process_bad_pid(mutable t: &testing::T) {
    let (mutable p, mutable err) = find_process(-1)
    if err != nil {
        t.fatalf("unexpected FindProcess error: %v", err)
    }
    err = p.signal(0 as syscall::Signal)
    if err == nil {
        t.error("p.Signal succeeded unexpectedly")
    }
}
