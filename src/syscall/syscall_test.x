// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/syscall_test.go
module syscall_test

import internal.testenv
import os
import runtime
import syscall
import testing
import unsafe as _

//go:linkname test_set_getenv syscall.testSetGetenv
function test_set_getenv(mutable t: &testing::T, key: string, value: string) {
    let err = syscall::setenv(key, value)
    if err != nil {
        t.fatalf("Setenv failed to set %q: %v", value, err)
    }
    let (newvalue, found) = syscall::getenv(key)
    if not found {
        t.fatalf("Getenv failed to find %v variable (want value %q)", key, value)
    }
    if newvalue != value {
        t.fatalf("Getenv(%v) = %q; want %q", key, newvalue, value)
    }
}

//go:linkname test_env syscall.TestEnv
export function test_env(t: &testing::T) {
    test_set_getenv(t, "TESTENV", "AVALUE")
    test_set_getenv(t, "TESTENV", "")
}

//go:linkname test_exec_err_permuted_fds syscall.TestExecErrPermutedFds
// Check that permuting child process fds doesn't interfere with
// reporting of fork/exec status. See Issue 14979.
export function test_exec_err_permuted_fds(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let attr = &os::ProcAttr { files: [os::stdin, os::stderr, os::stdout] }
    let (_, err) = os::start_process("/", ["/"], attr)
    if err == nil {
        t.fatalf("StartProcess of invalid program returned err = nil")
    }
}

//go:linkname test_gettimeofday syscall.TestGettimeofday
export function test_gettimeofday(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.skip("not implemented on " + runtime::GOOS)
    }
    let tv = &syscall::Timeval {}
    {
        let err = syscall::gettimeofday(tv)
        if err != nil {
            t.fatal(err)
        }
    }
    if tv.sec == 0 and tv.usec == 0 {
        t.fatal("Sec and Usec both zero")
    }
}
