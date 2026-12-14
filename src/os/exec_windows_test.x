// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/os/exec_windows_test.go
module os_test

import internal.testenv
import io
import os as .
import path.filepath
import sync
import syscall
import testing
import time
import unsafe as _

//go:linkname test_remove_all_with_executed_process os.TestRemoveAllWithExecutedProcess
export function test_remove_all_with_executed_process(mutable t: &testing::T) {
    if testing::short() {
        t.skip("slow test; skipping")
    }
    testenv::must_have_exec(t)
    let (name, mutable err) = executable()
    if err != nil {
        t.fatal(err)
    }
    let mutable r: &os::File = nil
    (r, err) = open(name)
    if err != nil {
        t.fatal(err)
    }
    defer r.close()
    const N = 100
    let mutable execs: [string; N] = ([string; 100])::zero()
    {
        let mutable i = 0
        while i < N {
            {
                let (_, err) = r.seek(0, io::SEEK_START)
                if err != nil {
                    t.fatal(err)
                }
            }
            let name = filepath::join(t.temp_dir(), "test.exe")
            execs[i] = name
            let (mutable w, mutable err) = create(name)
            if err != nil {
                t.fatal(err)
            }
            {
                (_, err) = io::copy(w, r)
                if err != nil {
                    w.close()
                    t.fatal(err)
                }
            }
            {
                let err = w.sync()
                if err != nil {
                    w.close()
                    t.fatal(err)
                }
            }
            {
                err = w.close()
                if err != nil {
                    t.fatal(err)
                }
            }
            i += 1
        }
    }
    let mutable wg = sync::WaitGroup {}
    wg.add(N)
    {
        let mutable i = 0
        while i < N {
            concurrently { function(i: integer) {
                defer wg.done()
                let name = execs[i]
                let dir = filepath::dir(name)
                let mutable cmd = testenv::command(t, name, "-test.run=^$")
                {
                    let err = cmd.run()
                    if err != nil {
                        t.errorf("exec failed: %v", err)
                    }
                }
                err = remove_all(dir)
                if err != nil {
                    t.errorf("RemoveAll failed: %v", err)
                }
            }(i) }
            i += 1
        }
    }
    wg.wait()
}

//go:linkname test_process_with_handle_windows os.TestProcessWithHandleWindows
export function test_process_with_handle_windows(mutable t: &testing::T) {
    const ENV_VAR = "OSTEST_PROCESS_WITH_HANDLE"
    if getenv(ENV_VAR) != "" {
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
    let mutable called = false
    let err = cmd.process.with_handle(function(handle: uintptr) {
        called = true
        let mutable u = syscall::Rusage {}
        let e = syscall::get_process_times(handle as syscall::Handle, &u.creation_time, &u.exit_time, &u.kernel_time, &u.user_time)
        if e != nil {
            t.errorf("Using process handle failed: %v", new_syscall_error("GetProcessTimes", e))
        }
    })
    if err != nil {
        t.fatalf("WithHandle: got error %v, want nil", err)
    }
    if not called {
        t.fatal("WithHandle did not call the callback function")
    }
}
