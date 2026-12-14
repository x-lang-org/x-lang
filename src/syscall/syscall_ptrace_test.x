// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || linux || netbsd || openbsd

// X 0.0.1 — src/syscall/syscall_ptrace_test.x
module syscall_test

import internal.testenv
import os
import os.exec
import syscall
import testing
import unsafe as _

//x:linkname test_exec_ptrace syscall.TestExecPtrace
export function test_exec_ptrace(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let (bin, mutable err) = exec::look_path("sh")
    if err != nil {
        t.skipf("skipped because sh is not available")
    }
    let attr = &os::ProcAttr { sys: &syscall::SysProcAttr { ptrace: true } }
    let mutable proc: &os::Process = nil
    (proc, err) = os::start_process(bin, [bin], attr)
    if err == nil {
        proc.kill()
    }
    if err != nil and not os::is_permission(err) {
        t.fatalf("StartProcess with ptrace enabled failed: %v", err)
    }
}
