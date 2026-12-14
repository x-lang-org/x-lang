// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/helper_test.go
module testing_test

import internal.testenv
import os
import regexp
import strings
import testing

export function test_tb_helper(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        test_test_helper(t)
        t.common.helper()
        t.common.error("8")
        return
    }
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestTBHelper$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    let want = "--- FAIL: TestTBHelper \\([^)]+\\)\n    helperfuncs_test.go:15: 0\n    helperfuncs_test.go:47: 1\n    helperfuncs_test.go:24: 2\n    helperfuncs_test.go:49: 3\n    helperfuncs_test.go:56: 4\n    --- FAIL: TestTBHelper/sub \\([^)]+\\)\n        helperfuncs_test.go:59: 5\n        helperfuncs_test.go:24: 6\n        helperfuncs_test.go:58: 7\n    --- FAIL: TestTBHelper/sub2 \\([^)]+\\)\n        helperfuncs_test.go:80: 11\n    helperfuncs_test.go:84: recover 12\n    helperfuncs_test.go:86: GenericFloat64\n    helperfuncs_test.go:87: GenericInt\n    helper_test.go:22: 8\n    helperfuncs_test.go:73: 9\n    helperfuncs_test.go:69: 10\n"
    if not regexp::must_compile(want).match(out) {
        t.common.errorf("got output:\n\n%s\nwant matching:\n\n%s", out, want)
    }
}

export function test_tb_helper_parallel(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        parallel_test_helper(t)
        return
    }
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestTBHelperParallel$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    t.common.logf("output:\n%s", out)
    let lines = strings::split(strings::trim_space(out as string), "\n")
    // We expect to see one "--- FAIL" line at the start
    // of the log, five lines of "parallel" logging,
    // and a final "FAIL" line at the end of the test.
    const WANT_LINES = 7
    if lines.length() != WANT_LINES {
        t.common.fatalf("parallelTestHelper gave %d lines of output; want %d", lines.length(), WANT_LINES)
    }
    let want = "helperfuncs_test.go:24: parallel"
    {
        let got = strings::trim_space(lines[1])
        if got != want {
            t.common.errorf("got second output line %q; want %q", got, want)
        }
    }
}

// Issue 72794.
export function test_helper_range(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        range_helper_helper(t)
        return
    }
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestHelperRange$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    let want = "--- FAIL: TestHelperRange \\([^)]+\\)\n    helperfuncs_test.go:139: range\n    helperfuncs_test.go:139: range\n"
    if not regexp::must_compile(want).match(out) {
        t.common.errorf("got output:\n\n%s\nwant matching:\n\n%s", out, want)
    }
}

export function benchmark_tb_helper(mutable b: &testing::B) {
    let f1 = function() {
        b.common.helper()
    }
    let f2 = function() {
        b.common.helper()
    }
    b.reset_timer()
    b.report_allocs()
    {
        let mutable i = 0
        while i < b.n {
            if i & 1 == 0 {
                f1()
            } else {
                f2()
            }
            i += 1
        }
    }
}
