// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/os/exec/exec_posix_test.go
module exec_test

import fmt
import internal.testenv
import io
import os
import os.exec
import os.signal
import os.user
import path.filepath
import runtime
import slices
import strconv
import strings
import sync
import syscall
import testing
import time

function init() {
    register_helper_command("pwd", cmd_pwd)
    register_helper_command("signaltest", cmd_signal_test)
}

function cmd_pwd(_: [string]...) {
    let (pwd, err) = os::getwd()
    if err != nil {
        fmt::fprintln(os::stderr, err)
        os::exit(1)
    }
    fmt::println(pwd)
}

export function test_credential_no_set_groups(mutable t: &testing::T) {
    if runtime::GOOS == "android" {
        may_skip_helper_command("echo")
        t.common.skip("unsupported on Android")
    }
    t.parallel()
    let (u, mutable err) = user::current()
    if err != nil {
        t.common.fatalf("error getting current user: %v", err)
    }
    let mutable uid: integer = 0
    (uid, err) = strconv::atoi(u.uid)
    if err != nil {
        t.common.fatalf("error converting Uid=%s to integer: %v", u.uid, err)
    }
    let mutable gid: integer = 0
    (gid, err) = strconv::atoi(u.gid)
    if err != nil {
        t.common.fatalf("error converting Gid=%s to integer: %v", u.gid, err)
    }
    let mutable cmd = helper_command(t, "echo", "foo")
    cmd.sys_proc_attr = &syscall::SysProcAttr { credential: &syscall::Credential { uid: uid as uint32, gid: gid as uint32, no_set_groups: true } }
    {
        err = cmd.run()
        if err != nil {
            t.common.errorf("Failed to run command: %v", err)
        }
    }
}

// For issue #19314: make sure that SIGSTOP does not cause the process
// to appear done.
export function test_waitid(mutable t: &testing::T) {
    t.parallel()
    let mutable cmd = helper_command(t, "pipetest")
    let (stdin, mutable err) = cmd.stdin_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable stdout: io::ReadCloser = nil
    (stdout, err) = cmd.stdout_pipe()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatal(err)
        }
    }
    // Wait for the child process to come up and register any signal handlers.
    const MSG = "O:ping\n"
    {
        let (_, err) = io::write_string(stdin, MSG)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let buf = ([byte])::with_length(MSG.length())
    {
        let (_, err) = io::read_full(stdout, buf)
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let err = cmd.process.signal(syscall::SIGSTOP)
        if err != nil {
            cmd.process.kill()
            t.common.fatal(err)
        }
    }
    let ch = Channel<Error>::new()
    concurrently { function() {
        ch.send(cmd.wait())
    }() }
    if testing::short() {
        time::sleep(1 * time::MILLISECOND)
    } else {
        time::sleep(10 * time::MILLISECOND)
    }
    {
        let err = cmd.process.signal(syscall::SIGCONT)
        if err != nil {
            t.common.error(err)
            syscall::kill(cmd.process.pid, syscall::SIGCONT)
        }
    }
    stdin.close()
    err = ch.receive()
    if err != nil {
        t.common.fatal(err)
    }
}

// https://go.dev/issue/50599: if Env is not set explicitly, setting Dir should
// implicitly update PWD to the correct path, and Environ should list the
// updated value.
export function test_implicit_pwd(mutable t: &testing::T) {
    t.parallel()
    let (cwd, err) = os::getwd()
    if err != nil {
        t.common.fatal(err)
    }
    let cases: [struct { name: string, dir: string, want: string }] = [
        struct { name: string, dir: string, want: string } { name: "empty", dir: "", want: cwd },
        struct { name: string, dir: string, want: string } { name: "dot", dir: ".", want: cwd },
        struct { name: string, dir: string, want: string } { name: "dotdot", dir: "..", want: filepath::dir(cwd) },
        struct { name: string, dir: string, want: string } { name: "PWD", dir: cwd, want: cwd },
        struct { name: string, dir: string, want: string } { name: "PWDdotdot", dir: cwd + (filepath::SEPARATOR as string) + "..", want: filepath::dir(cwd) }
    ]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable cmd = helper_command(t, "pwd")
            if cmd.env != nil {
                t.common.fatalf("test requires helperCommand not to set Env field")
            }
            cmd.dir = tc.dir
            let mutable pwds: [string] = nil
            for kv in cmd.environ() {
                if strings::has_prefix(kv, "PWD=") {
                    pwds = pwds.appending(strings::trim_prefix(kv, "PWD="))
                }
            }
            let mutable want_pw_ds = [tc.want]
            if tc.dir == "" {
                {
                    let (_, ok) = os::lookup_env("PWD")
                    if not ok {
                        want_pw_ds = nil
                    }
                }
            }
            if not slices::equal(pwds, want_pw_ds) {
                t.common.errorf("PWD entries in cmd.Environ():\n\t%s\nwant:\n\t%s", strings::join(pwds, "\n\t"), strings::join(want_pw_ds, "\n\t"))
            }
            cmd.stderr = &strings::Builder {}
            let (out, err) = cmd.output()
            if err != nil {
                t.common.fatalf("%v:\n%s", err, cmd.stderr)
            }
            let got = strings::trim(out as string, "\r\n")
            t.common.logf("in\n\t%s\n`pwd` reported\n\t%s", tc.dir, got)
            if got != tc.want {
                t.common.errorf("want\n\t%s", tc.want)
            }
        })
    }
}

// However, if cmd.Env is set explicitly, setting Dir should not override it.
// (This checks that the implementation for https://go.dev/issue/50599 doesn't
// break existing users who may have explicitly mismatched the PWD variable.)
export function test_explicit_pwd(mutable t: &testing::T) {
    t.parallel()
    may_skip_helper_command("pwd")
    testenv::must_have_symlink(t)
    let (cwd, err) = os::getwd()
    if err != nil {
        t.common.fatal(err)
    }
    let link = filepath::join(t.common.temp_dir(), "link")
    {
        let err = os::symlink(cwd, link)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let cases: [struct { name: string, dir: string, pwd: string }] = [struct { name: string, dir: string, pwd: string } { name: "original PWD", pwd: cwd }, struct { name: string, dir: string, pwd: string } { name: "link PWD", pwd: link }, struct { name: string, dir: string, pwd: string } { name: "in link with original PWD", dir: link, pwd: cwd }, struct { name: string, dir: string, pwd: string } { name: "in dir with link PWD", dir: cwd, pwd: link }]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            t.parallel()
            let mutable cmd = helper_command(t, "pwd")
            cmd.env = cmd.environ().appending("PWD=" + tc.pwd)
            cmd.dir = tc.dir
            let mutable pwds: [string] = nil
            for kv in cmd.environ() {
                if strings::has_prefix(kv, "PWD=") {
                    pwds = pwds.appending(strings::trim_prefix(kv, "PWD="))
                }
            }
            let want_pw_ds = [tc.pwd]
            if not slices::equal(pwds, want_pw_ds) {
                t.common.errorf("PWD entries in cmd.Environ():\n\t%s\nwant:\n\t%s", strings::join(pwds, "\n\t"), strings::join(want_pw_ds, "\n\t"))
            }
            cmd.stderr = &strings::Builder {}
            let (out, err) = cmd.output()
            if err != nil {
                t.common.fatalf("%v:\n%s", err, cmd.stderr)
            }
            let got = strings::trim(out as string, "\r\n")
            t.common.logf("in\n\t%s\nwith PWD=%s\nsubprocess os.Getwd() reported\n\t%s", tc.dir, tc.pwd, got)
            if got != tc.pwd {
                t.common.errorf("want\n\t%s", tc.pwd)
            }
        })
    }
}

// Issue 71828.
export function test_sigchld(mutable t: &testing::T) {
    let mutable cmd = helper_command(t, "signaltest")
    let (out, err) = cmd.combined_output()
    t.common.logf("%s", out)
    if err != nil {
        t.common.error(err)
    }
}

// cmdSignaltest is for TestSIGCHLD.
// This runs in a separate process because the bug only happened
// the first time that a child process was started.
function cmd_signal_test(_: [string]...) {
    let ch_sig = Channel<os::Signal>::new(1)
    signal::notify(ch_sig, syscall::SIGCHLD)
    let mutable wg = sync::WaitGroup {}
    wg.add(1)
    concurrently { function() {
        defer wg.done()
        let mutable c = 0
        for _ in ch_sig {
            c += 1
            fmt::printf("SIGCHLD %d\n", c)
            if c > 1 {
                fmt::println("too many SIGCHLD signals")
                os::exit(1)
            }
        }
    }() }
    defer function() {
        signal::reset(syscall::SIGCHLD)
        ch_sig.close()
        wg.wait()
    }()
    let (exe, err) = os::executable()
    if err != nil {
        fmt::printf("os.Executable failed: %v\n", err)
        os::exit(1)
    }
    let mutable cmd = exec::command(exe, "hang", "200ms")
    cmd.stdout = os::stdout
    cmd.stderr = os::stderr
    {
        let err = cmd.run()
        if err != nil {
            fmt::printf("failed to run child process: %v\n", err)
            os::exit(1)
        }
    }
}
