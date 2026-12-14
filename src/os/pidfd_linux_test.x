// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/pidfd_linux_test.go
module os_test

import errors
import internal.syscall.unix
import internal.testenv
import os
import os.exec
import syscall
import testing
import time
import unsafe as _

//go:linkname test_find_process_via_pidfd os.TestFindProcessViaPidfd
export function test_find_process_via_pidfd(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    {
        let err = os::check_pidfd_once()
        if err != nil {
            t.skipf("skipping: pidfd not available: %v", err)
        }
    }
    let (mutable p, mutable err) = os::start_process(testenv::go_tool_path(t), ["go"], &os::ProcAttr {})
    if err != nil {
        t.fatalf("starting test process: %v", err)
    }
    p.wait()
    let mutable proc: &os::Process = nil
    (proc, err) = os::find_process(p.pid)
    if err != nil {
        t.fatalf("FindProcess: got error %v, want <nil>", err)
    }
    if proc == nil {
        t.fatal("FindProcess: got nil, want non-nil")
    }
    if proc.status() != os::status_done {
        t.fatalf("got process status: %v, want %d", proc.status(), os::status_done)
    }
    {
        let err = proc.kill()
        if err != os::err_process_done {
            t.errorf("Kill: got %v, want %v", err, os::err_process_done)
        }
    }
    {
        let err = proc.signal(os::kill)
        if err != os::err_process_done {
            t.errorf("Signal: got %v, want %v", err, os::err_process_done)
        }
    }
    {
        let (_, err) = proc.wait()
        if not errors::is(err, syscall::ECHILD) {
            t.errorf("Wait: got %v, want %v", err, os::err_process_done)
        }
    }
    {
        let err = proc.release()
        if err != nil {
            t.fatalf("Release: got %v, want <nil>", err)
        }
    }
}

//go:linkname test_start_process_with_pidfd os.TestStartProcessWithPidfd
export function test_start_process_with_pidfd(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    t.parallel()
    {
        let err = os::check_pidfd_once()
        if err != nil {
            t.skipf("skipping: pidfd not available: %v", err)
        }
    }
    let mutable pidfd: integer = 0
    let (mutable p, mutable err) = os::start_process(testenv::go_tool_path(t), ["go"], &os::ProcAttr { sys: &syscall::SysProcAttr { pid_fd: &pidfd } })
    if err != nil {
        t.fatalf("starting test process: %v", err)
    }
    defer syscall::close(pidfd)
    {
        let (_, err) = p.wait()
        if err != nil {
            t.fatalf("Wait: got %v, want <nil>", err)
        }
    }
    err = unix::pid_fd_send_signal(pidfd as uintptr, 0 as syscall::Signal)
    if not errors::is(err, syscall::ESRCH) {
        t.errorf("SendSignal: got %v, want %v", err, syscall::ESRCH)
    }
}

//go:linkname test_pidfd_leak os.TestPidfdLeak
// Issue #69284
export function test_pidfd_leak(mutable t: &testing::T) {
    let exe = testenv::executable(t)
    // Find the next 10 descriptors.
    // We need to get more than one descriptor in practice;
    // the pidfd winds up not being the next descriptor.
    const COUNT = 10
    let mutable want = ([integer])::with_length(COUNT)
    for i in 0..<COUNT {
        let mutable err: Error = nil
        (want[i], err) = syscall::open(exe, syscall::O_RDONLY, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    for d in want {
        syscall::close(d)
    }
    for _ in 0..<10 {
        let mutable cmd = exec::command("/noSuchExecutable")
        cmd.run()
    }
    let mutable got = ([integer])::with_length(COUNT)
    for i in 0..<COUNT {
        let mutable err: Error = nil
        (got[i], err) = syscall::open(exe, syscall::O_RDONLY, 0)
        if err != nil {
            t.fatal(err)
        }
    }
    for d in got {
        syscall::close(d)
    }
    t.logf("got %v", got)
    t.logf("want %v", want)
    if got[COUNT - 1] > want[COUNT - 1] + 5 {
        t.errorf("got descriptor %d, want %d", got[COUNT - 1], want[COUNT - 1])
    }
}

//go:linkname test_process_with_handle_linux os.TestProcessWithHandleLinux
export function test_process_with_handle_linux(mutable t: &testing::T) {
    t.parallel()
    let have_pidfd = os::check_pidfd_once() == nil
    const ENV_VAR = "OSTEST_PROCESS_WITH_HANDLE"
    if os::getenv(ENV_VAR) != "" {
        time::sleep(1 * time::MINUTE)
        return
    }
    let mutable cmd = testenv::command_context(t, t.context(), testenv::executable(t), "-test.run=^" + t.name() + "$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending(ENV_VAR + "=1")
    {
        let err = cmd.start()
        if err != nil {
            t.fatal(err)
        }
    }
    defer function() {
        cmd.process.kill()
        cmd.wait()
    }()
    const SIG = syscall::SIGINT
    let mutable called = false
    let err = cmd.process.with_handle(function(pidfd: uintptr) {
        called = true
        let err = unix::pid_fd_send_signal(pidfd, SIG)
        if err != nil {
            t.errorf("PidFDSendSignal: got error %v, want nil", err)
        }
    })
    if not have_pidfd and err == nil {
        t.fatal("WithHandle: got nil, want error")
    }
    if have_pidfd and err != nil {
        t.fatalf("WithHandle: got error %v, want nil", err)
    }
    if have_pidfd != called {
        t.fatalf("WithHandle: havePidfd is %v, but called is %v", have_pidfd, called)
    }
    if called {
        let mutable err = cmd.wait()
        if err == nil {
            t.fatal("Wait: want error, got nil")
        }
        let st = assert_as<syscall::WaitStatus>(cmd.process_state.sys())
        if not st.signaled() {
            t.fatal("ProcessState: want Signaled, got", err)
        }
        {
            let got_sig = st.signal()
            if SIG != got_sig {
                t.fatalf("ProcessState.Signal: want %v, got %v", SIG, got_sig)
            }
        }
        called = false
        err = cmd.process.with_handle(function(_: uintptr) {
            called = true
        })
        if err != os::err_process_done {
            t.fatalf("WithHandle: want os.ErrProcessDone, got %v", err)
        }
        if called {
            t.fatal("called: want false, got true")
        }
    }
}
