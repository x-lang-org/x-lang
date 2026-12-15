// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build unix

// X 0.0.1 — src/cmd/go/internal/verylongtest/go_unix_test.x
module verylongtest

import bufio
import context
import internal.testenv
import io
import os
import os.exec
import path.filepath
import strings
import syscall
import testing

export function test_go_build_umask(mutable t: &testing::T) {
    testenv::must_have_go_build(t)
    let mask = syscall::umask(0o077)
    defer syscall::umask(mask)
    let (gotool, mutable err) = testenv::go_tool()
    if err != nil {
        t.fatal(err)
    }
    let (tmpdir, _re_0_1) = os::mkdir_temp("", "")
    err = _re_0_1
    if err != nil {
        t.fatal(err)
    }
    t.cleanup(function() {
        {
            let err = os::remove_all(tmpdir)
            if err != nil {
                t.fatal(err)
            }
        }
    })
    err = os::write_file(filepath::join(tmpdir, "x.go"), "package main; func main() {}" as [byte], 0o666)
    if err != nil {
        t.fatal(err)
    }
    let control = filepath::join(tmpdir, "control")
    {
        let err = os::write_file(control, "#!/bin/sh\nexit 0" as [byte], 0o777)
        if err != nil {
            t.fatal(err)
        }
    }
    let (cfi, _re_1_1) = os::stat(control)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    let exe = filepath::join(tmpdir, "x")
    {
        let err = exec::command(gotool, "build", "-o", exe, filepath::join(tmpdir, "x.go")).run()
        if err != nil {
            t.fatal(err)
        }
    }
    let (fi, _re_2_1) = os::stat(exe)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    let got = fi.mode()
    let want = cfi.mode()
    if got == want {
        t.logf("wrote x with mode %v", got)
    } else {
        t.fatalf("wrote x with mode %v, wanted no 0077 bits (%v)", got, want)
    }
}

// test_test_interrupt verifies the fix for issue #60203.
// If the whole process group for a 'go test' invocation receives
// SIGINT (as would be sent by pressing ^C on a console),
// it should return quickly, not deadlock.
export function test_test_interrupt(mutable t: &testing::T) {
    if testing::short() {
        t.skipf("skipping in short mode: test executes many subprocesses")
    }
    testenv::must_have_go_build(t)
    let (gotool, mutable err) = testenv::go_tool()
    if err != nil {
        t.fatal(err)
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable cmd = testenv::command_context(t, ctx, gotool, "test", "std", "-short", "-count=1")
    cmd.sys_proc_attr = &syscall::SysProcAttr { setpgid: true }
    cmd.cancel = function() -> Error {
        let pgid = cmd.process.pid
        return syscall::kill(-pgid, syscall::SIGINT)
    }
    let (pipe, _re_3_1) = cmd.stdout_pipe()
    err = _re_3_1
    if err != nil {
        t.fatal(err)
    }
    t.logf("running %v", cmd)
    {
        let err = cmd.start()
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable stdout = &strings::Builder {}
    let mutable r = bufio::new_reader(pipe)
    let (line, _re_4_1) = r.read_string('\n')
    err = _re_4_1
    if err != nil {
        t.fatal(err)
    }
    stdout.write_string(line)
    cancel()
    io::copy(stdout, r)
    if stdout.len() > 0 {
        t.logf("stdout:\n%s", stdout)
    }
    err = cmd.wait()
    let (mutable ee, _) = try_as<&exec::ExitError>(err)
    if ee == nil {
        t.fatalf("unexpectedly finished with nonzero status")
    }
    if ee.stderr.length() > 0 {
        t.logf("stderr:\n%s", ee.stderr)
    }
    if not ee.process_state.exited() {
        t.fatalf("'go test' did not exit after interrupt: %v", err)
    }
    t.logf("interrupted tests without deadlocking")
}
