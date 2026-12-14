// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd || linux

// Translated from go1.27.5 src/syscall/exec_pdeathsig_test.go
module syscall_test

import bufio
import fmt
import internal.testenv
import io
import os
import os.exec
import os.signal
import os.user
import path.filepath
import strconv
import strings
import syscall
import testing
import unsafe as _

//go:linkname test_death_signal_setuid syscall.TestDeathSignalSetuid
// test_death_signal_setuid verifies that a command run with a different UID still
// receives PDeathsig; it is a regression test for https://go.dev/issue/9686.
export function test_death_signal_setuid(mutable t: &testing::T) {
    if testing::short() {
        t.skipf("skipping test that copies its binary into temp dir")
    }
    let temp_dir = t.temp_dir()
    os::chmod(temp_dir, 0o755)
    let tmp_binary = filepath::join(temp_dir, filepath::base(os::args[0]))
    let (mutable src, mutable err) = os::open(os::args[0])
    if err != nil {
        t.fatalf("cannot open binary %q, %v", os::args[0], err)
    }
    defer src.close()
    let mutable dst: &os::File = nil
    (dst, err) = os::open_file(tmp_binary, os::O_WRONLY | os::O_CREATE | os::O_TRUNC, 0o755)
    if err != nil {
        t.fatalf("cannot create temporary binary %q, %v", tmp_binary, err)
    }
    {
        let (_, err) = io::copy(dst, src)
        if err != nil {
            t.fatalf("failed to copy test binary to %q, %v", tmp_binary, err)
        }
    }
    err = dst.close()
    if err != nil {
        t.fatalf("failed to close test binary %q, %v", tmp_binary, err)
    }
    let mutable cmd = testenv::command(t, tmp_binary)
    cmd.env = cmd.environ().appending("GO_DEATHSIG_PARENT=1")
    let mutable chld_stdin: io::WriteCloser = nil
    (chld_stdin, err) = cmd.stdin_pipe()
    if err != nil {
        t.fatalf("failed to create new stdin pipe: %v", err)
    }
    let mutable chld_stdout: io::ReadCloser = nil
    (chld_stdout, err) = cmd.stdout_pipe()
    if err != nil {
        t.fatalf("failed to create new stdout pipe: %v", err)
    }
    let mutable stderr = &strings::Builder {}
    cmd.stderr = stderr
    err = cmd.start()
    defer function() {
        chld_stdin.close()
        cmd.wait()
        if stderr.len() > 0 {
            t.logf("stderr:\n%s", stderr)
        }
    }()
    if err != nil {
        t.fatalf("failed to start first child process: %v", err)
    }
    let mutable chld_pipe = bufio::new_reader(chld_stdout)
    {
        let (mutable got, mutable err) = chld_pipe.read_string('\n')
        if got == "start\n" {
            syscall::kill(cmd.process.pid, syscall::SIGTERM)
            let want = "ok\n"
            {
                (got, err) = chld_pipe.read_string('\n')
                if got != want {
                    t.fatalf("expected %q, received %q, %v", want, got, err)
                }
            }
        } else if got == "skip\n" {
            t.skipf("skipping: parent could not run child program as selected user")
        } else {
            t.fatalf("did not receive start from child, received %q, %v", got, err)
        }
    }
}

//go:linkname death_signal_parent syscall.deathSignalParent
function death_signal_parent() {
    let mutable u: &user::User = nil
    let mutable err: Error = nil
    if os::getuid() == 0 {
        let mutable try_users = ["nobody"]
        if testenv::builder() != "" {
            try_users = try_users.appending("gopher")
        }
        for name in try_users {
            (u, err) = user::lookup(name)
            if err == nil {
                break
            }
            fmt::fprintf(os::stderr, "Lookup(%q): %v\n", name, err)
        }
    }
    if u == nil {
        (u, err) = user::current()
        if err != nil {
            fmt::fprintln(os::stderr, err)
            os::exit(1)
        }
    }
    let mutable uid: uint64 = 0
    (uid, err) = strconv::parse_uint(u.uid, 10, 32)
    if err != nil {
        fmt::fprintf(os::stderr, "invalid UID: %v\n", err)
        os::exit(1)
    }
    let mutable gid: uint64 = 0
    (gid, err) = strconv::parse_uint(u.gid, 10, 32)
    if err != nil {
        fmt::fprintf(os::stderr, "invalid GID: %v\n", err)
        os::exit(1)
    }
    let mutable cmd = exec::command(os::args[0])
    cmd.env = os::environ().appending_all(["GO_DEATHSIG_PARENT=", "GO_DEATHSIG_CHILD=1"])
    cmd.stdin = os::stdin
    cmd.stdout = os::stdout
    let mutable attrs = syscall::SysProcAttr { pdeathsig: syscall::SIGUSR1, credential: &syscall::Credential { uid: uid as uint32, gid: gid as uint32 } }
    cmd.sys_proc_attr = &attrs
    fmt::fprintf(os::stderr, "starting process as user %q\n", u.username)
    {
        let err = cmd.start()
        if err != nil {
            fmt::fprintln(os::stderr, err)
            if testenv::syscall_is_not_supported(err) {
                fmt::println("skip")
                os::exit(0)
            }
            os::exit(1)
        }
    }
    cmd.wait()
    os::exit(0)
}

//go:linkname death_signal_child syscall.deathSignalChild
function death_signal_child() {
    let c = Channel<os::Signal>::new(1)
    signal::notify(c, syscall::SIGUSR1)
    concurrently { function() {
        c.receive()
        fmt::println("ok")
        os::exit(0)
    }() }
    fmt::println("start")
    let buf = ([byte])::with_length(32)
    os::stdin.read(buf)
    fmt::println("not ok")
    os::exit(1)
}
