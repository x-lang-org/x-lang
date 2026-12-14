// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo && !windows
// Issue 18146: pthread_create failure during syscall.Exec.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue18146.go
module cgotest

import bytes
import crypto.md5
import internal.testenv
import os
import os.exec
import runtime
import syscall
import testing
import time

function test18146(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in short mode")
    }
    if runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        t.common.skipf("skipping flaky test on %s; see golang.org/issue/18202", runtime::GOOS)
    }
    if runtime::GOARCH == "mips" or runtime::GOARCH == "mips64" {
        t.common.skipf("skipping on %s", runtime::GOARCH)
    }
    let mutable attempts = 1000
    let threads = 4
    let mutable nproc: integer = 0
    let mutable set_nproc = true
    when runtime::GOOS is {
        "aix" => {
            nproc = 9
        }
        "linux" => {
            nproc = 6
        }
        "darwin" | "dragonfly" | "freebsd" | "netbsd" | "openbsd" => {
            nproc = 7
        }
        _ => {
            set_nproc = false
        }
    }
    if set_nproc {
        let mutable rlim = syscall::Rlimit {}
        if syscall::getrlimit(nproc, &rlim) == nil {
            let max = (rlim.cur as integer) / (threads + 5)
            if attempts > max {
                t.common.logf("lowering attempts from %d to %d for RLIMIT_NPROC", attempts, max)
                attempts = max
            }
        }
    }
    if os::getenv("test18146") == "exec" {
        runtime::gomaxprocs(1)
        {
            let mutable n = threads
            while n > 0 {
                concurrently { function() {
                    loop {
                        _ = md5::sum("Hello, !" as [byte])
                    }
                }() }
                n -= 1
            }
        }
        runtime::gomaxprocs(threads)
        let argv = os::args.appending("-test.run=^$")
        {
            let err = syscall::exec(testenv::executable(t), argv, os::environ())
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    let mutable cmds: [&exec::Cmd] = nil
    defer function() {
        for cmd in cmds {
            cmd.process.kill()
        }
    }()
    let args = (nil as [string]).extend(os::args[1..]).appending("-test.run=^Test18146$")
    {
        let mutable n = attempts
        while n > 0 {
            let mutable cmd = exec::command(testenv::executable(t), args...)
            cmd.env = os::environ().appending("test18146=exec")
            let buf = bytes::new_buffer(nil)
            cmd.stdout = buf
            cmd.stderr = buf
            {
                let mutable err = cmd.start()
                if err != nil {
                    {
                        let (pe, ok) = try_as<&os::PathError>(err)
                        if ok {
                            err = pe.err
                        }
                    }
                    {
                        let (se, ok) = try_as<syscall::Errno>(err)
                        if ok and (se == syscall::EAGAIN or se == syscall::EMFILE) {
                            time::sleep(time::MILLISECOND)
                            n -= 1
                            continue
                        }
                    }
                    t.common.error(err)
                    return
                }
            }
            cmds = cmds.appending(cmd)
            n -= 1
        }
    }
    let mutable failures = 0
    for cmd in cmds {
        let err = cmd.wait()
        if err == nil {
            continue
        }
        t.common.errorf("syscall.Exec failed: %v\n%s", err, cmd.stdout)
        failures += 1
    }
    if failures > 0 {
        t.common.logf("Failed %v of %v attempts.", failures, cmds.length())
    }
}
