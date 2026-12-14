// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/signal_linux_test.go
module runtime_test

import bufio
import bytes
import errors
import internal.testenv
import io
import os
import os.exec
import strings
import syscall
import testing
import unsafe as _

//go:linkname test_signal_pid1 runtime.TestSignalPid1
// test_signal_pid1 verifies that a Go program running as PID 1 with no
// SIGTERM handler provides a sane exit code upon receiving SIGTERM.
// The test is Linux-specific because it uses CLONE_NEWPID to run as PID 1.
export function test_signal_pid1(mutable t: &testing::T) {
    t.parallel()
    let (exe, mutable err) = build_test_prog(t, "testprog")
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = testenv::command(t, exe, "SignalPid1")
    cmd.sys_proc_attr = &syscall::SysProcAttr { cloneflags: syscall::CLONE_NEWPID | syscall::CLONE_NEWUSER, uid_mappings: [syscall::SysProcIDMap { container_id: 0, host_id: os::getuid(), size: 1 }], gid_mappings: [syscall::SysProcIDMap { container_id: 0, host_id: os::getgid(), size: 1 }] }
    let mutable stdout: io::ReadCloser = nil
    (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        t.fatal(err)
    }
    let mutable stderr = bytes::Buffer {}
    cmd.stderr = &stderr
    {
        let err = cmd.start()
        if err != nil {
            t.skipf("cannot create PID namespace (may require unprivileged user namespaces): %v", err)
        }
    }
    let mutable waited = false
    defer function() {
        if not waited {
            cmd.process.kill()
            cmd.wait()
        }
    }()
    let mutable r = bufio::new_reader(stdout)
    let mutable line: string = ""
    (line, err) = r.read_string('\n')
    if err != nil {
        t.fatalf("reading from child: %v", err)
    }
    if strings::trim_right(line, "\n") != "ready" {
        t.fatalf("unexpected output from child: %q", line)
    }
    concurrently { io::copy(io::discard, r) }
    const SIGNAL = syscall::SIGTERM
    const EXP_EXIT_CODE = (128 + SIGNAL) as integer
    {
        let err = cmd.process.signal(SIGNAL)
        if err != nil {
            t.fatalf("sending signal %d (%q): %v", SIGNAL, SIGNAL, err)
        }
    }
    err = cmd.wait()
    waited = true
    t.logf("child: %v", err)
    {
        let s = stderr.string()
        if s != "" {
            t.fatalf("child stderr: %s", s)
        }
    }
    {
        let (mutable exit_err, ok) = errors::as_type<&exec::ExitError>(err)
        if ok {
            {
                let (status, ok) = try_as<syscall::WaitStatus>(exit_err.process_state.sys())
                if ok {
                    {
                        let ec = status.exit_status()
                        if ec == EXP_EXIT_CODE {
                            return
                        }
                    }
                }
            }
        }
    }
    t.errorf("Want child exited with %d, got: %+v", EXP_EXIT_CODE, err)
}
