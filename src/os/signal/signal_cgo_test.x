// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (darwin || dragonfly || freebsd || (linux && !android) || netbsd || openbsd) && cgo
// Note that this test does not work on Solaris: issue #22849.
// Don't run the test on Android because at least some versions of the
// C library do not define the posix_openpt function.

// Translated from go1.27.5 src/os/signal/signal_cgo_test.go
module signal_test

import context
import encoding.binary
import fmt
import internal.syscall.unix
import internal.testenv
import internal.testpty
import os
import os.signal
import runtime
import strconv
import syscall
import testing
import time
import unsafe as _

const PTY_FD = 3

const CONTROL_FD = 4

//go:linkname test_terminal_signal os/signal.TestTerminalSignal
// test_terminal_signal tests that read from a pseudo-terminal does not return an
// error if the process is SIGSTOP'd and put in the background during the read.
// This test simulates stopping a Go process running in a shell with ^Z and
// then resuming with `fg`.
// This is a regression test for https://go.dev/issue/22838. On Darwin, PTY
// reads return EINTR when this occurs, and Go should automatically retry.
export function test_terminal_signal(mutable t: &testing::T) {
    if runtime::GOOS == "dragonfly" {
        t.skip("skipping: wait hangs on dragonfly; see https://go.dev/issue/56132")
    }
    let mutable scale = 1
    {
        let s = os::getenv("GO_TEST_TIMEOUT_SCALE")
        if s != "" {
            {
                let (sc, err) = strconv::atoi(s)
                if err == nil {
                    scale = sc
                }
            }
        }
    }
    let pause = (scale as time::Duration) * 10 * time::MILLISECOND
    let lvl = os::getenv("GO_TEST_TERMINAL_SIGNALS")
    when lvl is {
        "" => {
            break
        }
        "1" => {
            run_session_leader(t, pause)
            panic("unreachable")
        }
        "2" => {
            run_stopping_child()
            panic("unreachable")
        }
        _ => {
            fmt::fprintf(os::stderr, "unknown subprocess level %s\n", lvl)
            os::exit(1)
        }
    }
    t.parallel()
    let (mutable pty, proc_tty_name, mutable err) = testpty::open()
    if err != nil {
        let pty_err = assert_as<&testpty::PtyError>(err)
        if pty_err.func_name == "posix_openpt" and pty_err.errno == syscall::EACCES {
            t.skip("posix_openpt failed with EACCES, assuming chroot and skipping")
        }
        t.fatal(err)
    }
    defer pty.close()
    let mutable proc_tty: &os::File = nil
    (proc_tty, err) = os::open_file(proc_tty_name, os::O_RDWR, 0)
    if err != nil {
        t.fatal(err)
    }
    defer proc_tty.close()
    let mutable control_r: &os::File = nil
    let mutable control_w: &os::File = nil
    (control_r, control_w, err) = os::pipe()
    if err != nil {
        t.fatal(err)
    }
    let mutable ctx = context::background()
    let mutable cmd_args = ["-test.run=^TestTerminalSignal$"]
    {
        let (deadline, ok) = t.deadline()
        if ok {
            let d = time::until(deadline)
            let mutable cancel: context::CancelFunc = nil
            (ctx, cancel) = context::with_timeout(ctx, d)
            t.cleanup(cancel)
            cmd_args = cmd_args.appending(fmt::sprintf("-test.timeout=%v", d * 5 / 4))
        }
    }
    let mutable cmd = testenv::command_context(t, ctx, os::args[0], cmd_args...)
    cmd.env = os::environ().appending("GO_TEST_TERMINAL_SIGNALS=1")
    cmd.stdin = os::stdin
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    cmd.extra_files = [proc_tty, control_w]
    cmd.sys_proc_attr = &syscall::SysProcAttr { setsid: true, setctty: true, ctty: PTY_FD }
    {
        let err = cmd.start()
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let err = proc_tty.close()
        if err != nil {
            t.errorf("closing procTTY: %v", err)
        }
    }
    {
        let err = control_w.close()
        if err != nil {
            t.errorf("closing controlW: %v", err)
        }
    }
    let mutable b = ([byte])::with_length(8)
    let mutable n: integer = 0
    (n, err) = control_r.read(b)
    if err != nil {
        t.fatalf("error reading child pid: %v\n", err)
    }
    if n != 8 {
        t.fatalf("unexpected short read n = %d\n", n)
    }
    let pid = binary::little_endian.uint64(b[..])
    let mutable process: &os::Process = nil
    (process, err) = os::find_process(pid as integer)
    if err != nil {
        t.fatalf("unable to find child process: %v", err)
    }
    b = ([byte])::with_length(1)
    (_, err) = pty.read(b)
    if err != nil {
        t.fatalf("error reading from child: %v", err)
    }
    time::sleep(pause)
    t.logf("Sending ^Z...")
    {
        let (_, err) = pty.write([26])
        if err != nil {
            t.fatalf("writing ^Z to pty: %v", err)
        }
    }
    {
        let (_, err) = control_r.read(b)
        if err != nil {
            t.fatalf("error reading readiness: %v", err)
        }
    }
    t.logf("Sending SIGCONT...")
    {
        let err = process.signal(syscall::SIGCONT)
        if err != nil {
            t.fatalf("Signal(SIGCONT) got err %v want nil", err)
        }
    }
    {
        let (_, err) = pty.write(['\n'])
        if err != nil {
            t.fatalf("writing %q to pty: %v", "\n", err)
        }
    }
    t.logf("Waiting for exit...")
    {
        err = cmd.wait()
        if err != nil {
            t.errorf("subprogram failed: %v", err)
        }
    }
}

//go:linkname run_session_leader os/signal.runSessionLeader
// GO_TEST_TERMINAL_SIGNALS=1 subprocess above.
function run_session_leader(mutable t: &testing::T, pause: time::Duration) {
    signal::ignore(syscall::SIGTTOU)
    let pty = os::new_file(PTY_FD, "pty")
    let mutable control_w = os::new_file(CONTROL_FD, "control-pipe")
    let mutable ctx = context::background()
    let mutable cmd_args = ["-test.run=^TestTerminalSignal$"]
    {
        let (deadline, ok) = t.deadline()
        if ok {
            let d = time::until(deadline)
            let mutable cancel: context::CancelFunc = nil
            (ctx, cancel) = context::with_timeout(ctx, d)
            t.cleanup(cancel)
            cmd_args = cmd_args.appending(fmt::sprintf("-test.timeout=%v", d * 5 / 4))
        }
    }
    let mutable cmd = testenv::command_context(t, ctx, os::args[0], cmd_args...)
    cmd.env = os::environ().appending("GO_TEST_TERMINAL_SIGNALS=2")
    cmd.stdin = os::stdin
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    cmd.extra_files = [pty]
    cmd.sys_proc_attr = &syscall::SysProcAttr { foreground: true, ctty: PTY_FD }
    {
        let err = cmd.start()
        if err != nil {
            fmt::fprintf(os::stderr, "error starting second subprocess: %v\n", err)
            os::exit(1)
        }
    }
    let fn = function() -> Error {
        let b: [byte; 8] = ([byte; 8])::zero()
        binary::little_endian.put_uint64(b[..], cmd.process.pid as uint64)
        let (_, mutable err) = control_w.write(b[..])
        if err != nil {
            return fmt::errorf("error writing child pid: %w", err)
        }
        let mutable status: syscall::WaitStatus = 0
        loop {
            (_, err) = syscall::wait4(cmd.process.pid, &status, syscall::WUNTRACED, nil)
            if err != syscall::EINTR {
                break
            }
        }
        if err != nil {
            return fmt::errorf("error waiting for stop: %w", err)
        }
        if not status.stopped() {
            return fmt::errorf("unexpected wait status: %v", status)
        }
        let pgrp = syscall::getpgrp() as int32
        {
            let err = unix::tcsetpgrp(PTY_FD, pgrp)
            if err != nil {
                return fmt::errorf("error setting tty process group: %w", err)
            }
        }
        time::sleep(pause)
        let pid = cmd.process.pid as int32
        {
            let err = unix::tcsetpgrp(PTY_FD, pid)
            if err != nil {
                return fmt::errorf("error setting tty process group back: %w", err)
            }
        }
        {
            let (_, err) = control_w.write(b[..<1])
            if err != nil {
                return fmt::errorf("error writing readiness: %w", err)
            }
        }
        return nil
    }
    let err = fn()
    if err != nil {
        fmt::fprintf(os::stderr, "session leader error: %v\n", err)
        cmd.process.kill()
    }
    let werr = cmd.wait()
    if werr != nil {
        fmt::fprintf(os::stderr, "error running second subprocess: %v\n", err)
    }
    if err != nil or werr != nil {
        os::exit(1)
    }
    os::exit(0)
}

//go:linkname run_stopping_child os/signal.runStoppingChild
// GO_TEST_TERMINAL_SIGNALS=2 subprocess above.
function run_stopping_child() {
    let mutable pty = os::new_file(PTY_FD, "pty")
    let b: [byte; 1] = ([byte; 1])::zero()
    {
        let (_, err) = pty.write(b[..])
        if err != nil {
            fmt::fprintf(os::stderr, "error writing byte to PTY: %v\n", err)
            os::exit(1)
        }
    }
    let (_, err) = pty.read(b[..])
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    if b[0] == '\n' {
        fmt::println("read newline")
    } else {
        fmt::fprintf(os::stderr, "read 1 unexpected byte: %q\n", b)
        os::exit(1)
    }
    os::exit(0)
}
