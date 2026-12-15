// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/testing/helper_test.x
module testing_test

import internal.testenv
import os
import regexp
import strings
import testing

export function test_tb_helper(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        test_test_helper(t)
        t.helper()
        t.error("8")
        return
    }
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^test_tb_helper$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    let want = "--- FAIL: test_tb_helper \\([^)]+\\)\n    helperfuncs_test.x:12: 0\n    helperfuncs_test.x:42: 1\n    helperfuncs_test.x:21: 2\n    helperfuncs_test.x:44: 3\n    helperfuncs_test.x:49: 4\n    --- FAIL: test_tb_helper/sub \\([^)]+\\)\n        helperfuncs_test.x:51: 5\n        helperfuncs_test.x:21: 6\n        helperfuncs_test.x:50: 7\n    --- FAIL: test_tb_helper/sub2 \\([^)]+\\)\n        helperfuncs_test.x:64: 11\n    helperfuncs_test.x:65: recover 12\n    helperfuncs_test.x:66: GenericFloat64\n    helperfuncs_test.x:67: GenericInt\n    helper_test.x:18: 8\n    helperfuncs_test.x:60: 9\n    helperfuncs_test.x:56: 10\n"
    if not regexp::must_compile(want).match(out) {
        t.errorf("got output:\n\n%s\nwant matching:\n\n%s", out, want)
    }
}

export function test_tb_helper_parallel(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        parallel_test_helper(t)
        return
    }
    t.parallel()
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^test_tb_helper_parallel$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    t.logf("output:\n%s", out)
    let lines = strings::split(strings::trim_space(out as string), "\n")
    // We expect to see one "--- FAIL" line at the start
    // of the log, five lines of "parallel" logging,
    // and a final "FAIL" line at the end of the test.
    const WANT_LINES = 7
    if lines.length() != WANT_LINES {
        t.fatalf("parallelTestHelper gave %d lines of output; want %d", lines.length(), WANT_LINES)
    }
    let want = "helperfuncs_test.x:21: parallel"
    {
        let got = strings::trim_space(lines[1])
        if got != want {
            t.errorf("got second output line %q; want %q", got, want)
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
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^test_helper_range$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    let want = "--- FAIL: test_helper_range \\([^)]+\\)\n    helperfuncs_test.x:126: range\n    helperfuncs_test.x:126: range\n"
    if not regexp::must_compile(want).match(out) {
        t.errorf("got output:\n\n%s\nwant matching:\n\n%s", out, want)
    }
}

export function benchmark_tb_helper(mutable b: &testing::B) {
    let f1 = function() {
        b.helper()
    }
    let f2 = function() {
        b.helper()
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
