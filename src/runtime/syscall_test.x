// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/syscall_test.go
module runtime_test

import internal.testenv
import runtime
import testing
import unsafe as _

//go:linkname test_syscall_args runtime.TestSyscallArgs
export function test_syscall_args(mutable t: &testing::T) {
    if runtime::GOOS != "darwin" {
        t.skipf("skipping test: GOARCH=%s", runtime::GOARCH)
    }
    testenv::must_have_cgo(t)
    let (exe, err) = build_test_prog(t, "testsyscall")
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = testenv::command(t, exe)
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.fatalf("test program failed: %v\n%s", err, out)
        }
    }
}
