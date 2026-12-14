// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !linux && !windows

// Translated from go1.27.5 src/os/exec_nohandle_test.go
module os_test

import internal.testenv
import os as .
import testing
import time

export function test_process_with_handle_unsupported(mutable t: &testing::T) {
    const ENV_VAR = "OSTEST_PROCESS_WITH_HANDLE"
    if getenv(ENV_VAR) != "" {
        time::sleep(1 * time::MINUTE)
        return
    }
    let mutable cmd = testenv::command_context(t, t.common.context(), testenv::executable(t), "-test.run=^" + t.common.name() + "$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending(ENV_VAR + "=1")
    {
        let err = cmd.start()
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer function() {
        cmd.process.kill()
        cmd.wait()
    }()
    let err = cmd.process.with_handle(function(handle: uintptr) {
        t.common.errorf("WithHandle: callback called unexpectedly with handle=%v", handle)
    })
    if err != err_no_handle {
        t.common.fatalf("WithHandle: got error %v, want %v", err, err_no_handle)
    }
}
