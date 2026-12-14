// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/exec_unix_test.go
module syscall_test

import bytes
import fmt
import internal.testenv
import io
import math.rand
import os
import os.exec
import os.signal
import strconv
import syscall
import testing
import time

struct Command {
    pipe: io::WriteCloser,
    proc: &exec::Cmd,
    test: &testing::T,
}

export function (mutable c: &Command).info() -> (integer, integer) {
    let mutable pid: integer = 0
    let mutable pgrp: integer = 0
    pid = c.proc.process.pid
    let mutable err: Error = nil
    (pgrp, err) = syscall::getpgid(pid)
    if err != nil {
        c.test.common.fatal(err)
    }
    return (pid, pgrp)
}

export function (mutable c: &Command).start() {
    {
        let err = c.proc.start()
        if err != nil {
            c.test.common.fatal(err)
        }
    }
}

export function (mutable c: &Command).stop() {
    c.pipe.close()
    {
        let err = c.proc.wait()
        if err != nil {
            c.test.common.fatal(err)
        }
    }
}

function create(mutable t: &testing::T) -> &Command {
    testenv::must_have_exec(t)
    let mutable proc = exec::command("cat")
    let (stdin, err) = proc.stdin_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    return &Command { pipe: stdin, proc: proc, test: t }
}

function parent() -> (integer, integer) {
    return (syscall::getpid(), syscall::getpgrp())
}

export function test_zero_sys_proc_attr(mutable t: &testing::T) {
    let (ppid, ppgrp) = parent()
    let mutable cmd = create(t)
    cmd.start()
    defer cmd.stop()
    let (cpid, cpgrp) = cmd.info()
    if cpid == ppid {
        t.common.fatalf("Parent and child have the same process ID")
    }
    if cpgrp != ppgrp {
        t.common.fatalf("Child is not in parent's process group")
    }
}

export function test_setpgid(mutable t: &testing::T) {
    let (ppid, ppgrp) = parent()
    let mutable cmd = create(t)
    cmd.proc.sys_proc_attr = &syscall::SysProcAttr { setpgid: true }
    cmd.start()
    defer cmd.stop()
    let (cpid, cpgrp) = cmd.info()
    if cpid == ppid {
        t.common.fatalf("Parent and child have the same process ID")
    }
    if cpgrp == ppgrp {
        t.common.fatalf("Parent and child are in the same process group")
    }
    if cpid != cpgrp {
        t.common.fatalf("Child's process group is not the child's process ID")
    }
}

export function test_pgid(mutable t: &testing::T) {
    let (ppid, ppgrp) = parent()
    let mutable cmd1 = create(t)
    cmd1.proc.sys_proc_attr = &syscall::SysProcAttr { setpgid: true }
    cmd1.start()
    defer cmd1.stop()
    let (cpid1, cpgrp1) = cmd1.info()
    if cpid1 == ppid {
        t.common.fatalf("Parent and child 1 have the same process ID")
    }
    if cpgrp1 == ppgrp {
        t.common.fatalf("Parent and child 1 are in the same process group")
    }
    if cpid1 != cpgrp1 {
        t.common.fatalf("Child 1's process group is not its process ID")
    }
    let mutable cmd2 = create(t)
    cmd2.proc.sys_proc_attr = &syscall::SysProcAttr { setpgid: true, pgid: cpgrp1 }
    cmd2.start()
    defer cmd2.stop()
    let (cpid2, cpgrp2) = cmd2.info()
    if cpid2 == ppid {
        t.common.fatalf("Parent and child 2 have the same process ID")
    }
    if cpgrp2 == ppgrp {
        t.common.fatalf("Parent and child 2 are in the same process group")
    }
    if cpid2 == cpgrp2 {
        t.common.fatalf("Child 2's process group is its process ID")
    }
    if cpid1 == cpid2 {
        t.common.fatalf("Child 1 and 2 have the same process ID")
    }
    if cpgrp1 != cpgrp2 {
        t.common.fatalf("Child 1 and 2 are not in the same process group")
    }
}

export function test_foreground(mutable t: &testing::T) {
    signal::ignore(syscall::SIGTTIN, syscall::SIGTTOU)
    defer signal::reset()
    let (mutable tty, mutable err) = os::open_file("/dev/tty", os::O_RDWR, 0)
    if err != nil {
        t.common.skipf("Can't test Foreground. Couldn't open /dev/tty: %s", err)
    }
    defer tty.close()
    let tty_fd = tty.fd() as integer
    let mutable fpgrp: any = any::zero()
    (fpgrp, err) = syscall::tcgetpgrp(tty_fd)
    if err != nil {
        t.common.fatalf("Tcgetpgrp failed: %v", err)
    }
    if fpgrp == 0 {
        t.common.fatalf("Foreground process group is zero")
    }
    let (ppid, ppgrp) = parent()
    let mutable cmd = create(t)
    cmd.proc.sys_proc_attr = &syscall::SysProcAttr { ctty: tty_fd, foreground: true }
    cmd.start()
    let (cpid, cpgrp) = cmd.info()
    if cpid == ppid {
        t.common.fatalf("Parent and child have the same process ID")
    }
    if cpgrp == ppgrp {
        t.common.fatalf("Parent and child are in the same process group")
    }
    if cpid != cpgrp {
        t.common.fatalf("Child's process group is not the child's process ID")
    }
    cmd.stop()
    syscall::tcsetpgrp(tty_fd, fpgrp)
}

export function test_foreground_signal(mutable t: &testing::T) {
    let (mutable tty, mutable err) = os::open_file("/dev/tty", os::O_RDWR, 0)
    if err != nil {
        t.common.skipf("couldn't open /dev/tty: %s", err)
    }
    defer tty.close()
    let tty_fd = tty.fd() as integer
    let mutable fpgrp: any = any::zero()
    (fpgrp, err) = syscall::tcgetpgrp(tty_fd)
    if err != nil {
        t.common.fatalf("Tcgetpgrp failed: %v", err)
    }
    if fpgrp == 0 {
        t.common.fatalf("Foreground process group is zero")
    }
    defer function() {
        signal::ignore(syscall::SIGTTIN, syscall::SIGTTOU)
        syscall::tcsetpgrp(tty_fd, fpgrp)
        signal::reset()
    }()
    let ch1 = Channel<os::Signal>::new(1)
    let ch2 = Channel<boolean>::new()
    signal::notify(ch1, syscall::SIGTTIN, syscall::SIGTTOU)
    defer signal::stop(ch1)
    let mutable cmd = create(t)
    concurrently { function() {
        cmd.proc.sys_proc_attr = &syscall::SysProcAttr { ctty: tty_fd, foreground: true }
        cmd.start()
        cmd.stop()
        ch2.close()
    }() }
    let mutable timer = time::new_timer(30 * time::SECOND)
    defer timer.stop()
    loop {
        wait race {
            let sig = ch1.receive() => {
                t.common.errorf("unexpected signal %v", sig)
            }
            ch2.receive() => {
                return
            }
            timer.c.receive() => {
                t.common.fatal("timed out waiting for child process")
            }
        }
    }
}

// Test a couple of cases that SysProcAttr can't handle. Issue 29458.
export function test_invalid_exec(mutable t: &testing::T) {
    t.parallel()
    t.run("SetCtty-Foreground", function(mutable t: &testing::T) {
        t.parallel()
        let mutable cmd = create(t)
        cmd.proc.sys_proc_attr = &syscall::SysProcAttr { setctty: true, foreground: true, ctty: 0 }
        {
            let err = cmd.proc.start()
            if err == nil {
                t.common.error("expected error setting both SetCtty and Foreground")
            }
        }
    })
    t.run("invalid-Ctty", function(mutable t: &testing::T) {
        t.parallel()
        let mutable cmd = create(t)
        cmd.proc.sys_proc_attr = &syscall::SysProcAttr { setctty: true, ctty: 3 }
        {
            let err = cmd.proc.start()
            if err == nil {
                t.common.error("expected error with invalid Ctty value")
            }
        }
    })
}

// test_exec is for issue #41702.
export function test_exec(mutable t: &testing::T) {
    let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestExecHelper$")
    cmd.env = os::environ().appending("GO_WANT_HELPER_PROCESS=2")
    let (o, err) = cmd.combined_output()
    if err != nil {
        t.common.errorf("%s\n%v", o, err)
    }
}

// test_exec_helper is used by TestExec. It does nothing by itself.
// In testing on macOS 10.14, this used to fail with
// "signal: illegal instruction" more than half the time.
export function test_exec_helper(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "2" {
        return
    }
    os::setenv("GO_WANT_HELPER_PROCESS", "3")
    let stop = time::now().add(time::SECOND)
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function(i: integer) {
                let mutable r = rand::new(rand::new_source(i as int64))
                while time::now().before(stop) {
                    r.uint64()
                }
            }(i) }
            i += 1
        }
    }
    time::sleep(10 * time::MILLISECOND)
    let argv = [os::args[0], "-test.run=^TestExecHelper$"]
    syscall::exec(os::args[0], argv, os::environ())
    t.common.error("syscall.Exec returned")
}

// Test that rlimit values are restored by exec.
export function test_rlimit_restored(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "" {
        fmt::println(syscall::orig_rlimit_nofile().cur)
        os::exit(0)
    }
    let orig = syscall::orig_rlimit_nofile()
    if orig == nil {
        t.common.skip("skipping test because rlimit not adjusted at startup")
    }
    let exe = testenv::executable(t)
    let mutable cmd = testenv::command(t, exe, "-test.run=^TestRlimitRestored$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, mutable err) = cmd.combined_output()
    if out.length() > 0 {
        t.common.logf("%s", out)
    }
    if err != nil {
        t.common.fatalf("subprocess failed: %v", err)
    }
    let s = bytes::trim_space(out) as string
    let mutable v: uint64 = 0
    (v, err) = strconv::parse_uint(s, 10, 64)
    if err != nil {
        t.common.fatalf("could not parse %q as number: %v", s, v)
    }
    if v != orig.cur as uint64 {
        t.common.errorf("exec rlimit = %d, want %d", v, orig)
    }
}

export function test_fork_exec_nil_argv(mutable t: &testing::T) {
    defer function() {
        {
            let p = recover()
            if p != nil {
                t.common.fatal("forkExec panicked")
            }
        }
    }()
    syscall::fork_exec("/dev/null", nil, nil)
}
