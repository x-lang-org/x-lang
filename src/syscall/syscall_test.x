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

function test_set_getenv(mutable t: &testing::T, key: string, value: string) {
    let err = syscall::setenv(key, value)
    if err != nil {
        t.common.fatalf("Setenv failed to set %q: %v", value, err)
    }
    let (newvalue, found) = syscall::getenv(key)
    if not found {
        t.common.fatalf("Getenv failed to find %v variable (want value %q)", key, value)
    }
    if newvalue != value {
        t.common.fatalf("Getenv(%v) = %q; want %q", key, newvalue, value)
    }
}

export function test_env(t: &testing::T) {
    test_set_getenv(t, "TESTENV", "AVALUE")
    test_set_getenv(t, "TESTENV", "")
}

// Check that permuting child process fds doesn't interfere with
// reporting of fork/exec status. See Issue 14979.
export function test_exec_err_permuted_fds(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let attr = &os::ProcAttr { files: [os::stdin, os::stderr, os::stdout] }
    let (_, err) = os::start_process("/", ["/"], attr)
    if err == nil {
        t.common.fatalf("StartProcess of invalid program returned err = nil")
    }
}

export function test_gettimeofday(mutable t: &testing::T) {
    if runtime::GOOS == "js" {
        t.common.skip("not implemented on " + runtime::GOOS)
    }
    let tv = &syscall::Timeval {}
    {
        let err = syscall::gettimeofday(tv)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if tv.sec == 0 and tv.usec == 0 {
        t.common.fatal("Sec and Usec both zero")
    }
}
