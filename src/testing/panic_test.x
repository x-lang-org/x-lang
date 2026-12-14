// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/panic_test.go
module testing_test

import flag
import fmt
import internal.testenv
import os
import os.exec
import regexp
import runtime
import strings
import testing

let test_panic_test = flag::string("test_panic_test", "", "TestPanic: indicates which test should panic")

let test_panic_parallel = flag::bool("test_panic_parallel", false, "TestPanic: run subtests in parallel")

let test_panic_cleanup = flag::bool("test_panic_cleanup", false, "TestPanic: indicates whether test should call Cleanup")

let test_panic_cleanup_panic = flag::string("test_panic_cleanup_panic", "", "TestPanic: indicate whether test should call Cleanup function that panics")

export function test_panic(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let test_cases: [struct { desc: string, flags: [string], want: string }] = [
        struct { desc: string, flags: [string], want: string } { desc: "root test panics", flags: ["-test_panic_test=TestPanicHelper"], want: "\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n" },
        struct { desc: string, flags: [string], want: string } { desc: "subtest panics", flags: ["-test_panic_test=TestPanicHelper/1"], want: "\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" },
        struct { desc: string, flags: [string], want: string } { desc: "subtest panics with cleanup", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" },
        struct { desc: string, flags: [string], want: string } { desc: "subtest panics with outer cleanup panic", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_cleanup_panic=outer"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n" },
        struct { desc: string, flags: [string], want: string } { desc: "subtest panics with middle cleanup panic", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_cleanup_panic=middle"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" },
        struct { desc: string, flags: [string], want: string } { desc: "subtest panics with inner cleanup panic", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_cleanup_panic=inner"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" },
        struct { desc: string, flags: [string], want: string } { desc: "parallel subtest panics with cleanup", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_parallel"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" },
        struct { desc: string, flags: [string], want: string } { desc: "parallel subtest panics with outer cleanup panic", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_cleanup_panic=outer", "-test_panic_parallel"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n" },
        struct { desc: string, flags: [string], want: string } { desc: "parallel subtest panics with middle cleanup panic", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_cleanup_panic=middle", "-test_panic_parallel"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" },
        struct { desc: string, flags: [string], want: string } { desc: "parallel subtest panics with inner cleanup panic", flags: ["-test_panic_test=TestPanicHelper/1", "-test_panic_cleanup", "-test_panic_cleanup_panic=inner", "-test_panic_parallel"], want: "\nran inner cleanup 1\nran middle cleanup 1\nran outer cleanup\n--- FAIL: TestPanicHelper (N.NNs)\n    panic_test.go:NNN: TestPanicHelper\n    TestPanicHelper\n    --- FAIL: TestPanicHelper/1 (N.NNs)\n        panic_test.go:NNN: TestPanicHelper/1\n        TestPanicHelper/1\n" }
    ]
    for tc in test_cases {
        t.run(tc.desc, function(mutable t: &testing::T) {
            let mutable cmd = exec::command(testenv::executable(t), "-test.run=^TestPanicHelper$")
            cmd.args = cmd.args.extend(tc.flags)
            cmd.env = os::environ().appending("GO_WANT_HELPER_PROCESS=1")
            let (b, _) = cmd.combined_output()
            let got = b as string
            let want = strings::trim_space(tc.want)
            let re = make_regexp(want)
            {
                let (ok, err) = regexp::match_string(re, got)
                if not ok or err != nil {
                    t.common.errorf("output:\ngot:\n%s\nwant:\n%s", got, want)
                }
            }
        })
    }
}

function make_regexp(mutable s: string) -> string {
    s = regexp::quote_meta(s)
    s = strings::replace_all(s, ":NNN:", ":\\d+:")
    s = strings::replace_all(s, "N\\.NNs", "\\d*\\.\\d*s")
    return s
}

export function test_panic_helper(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "1" {
        return
    }
    t.common.log(t.common.name())
    t.common.output().write(t.common.name() as [byte])
    if t.common.name() == *test_panic_test {
        panic("panic")
    }
    when *test_panic_cleanup_panic is {
        "" | "outer" | "middle" | "inner" => {
        }
        _ => {
            t.common.fatalf("bad -test_panic_cleanup_panic: %s", *test_panic_cleanup_panic)
        }
    }
    t.common.cleanup(function() {
        fmt::println("ran outer cleanup")
        if *test_panic_cleanup_panic == "outer" {
            panic("outer cleanup")
        }
    })
    {
        let mutable i = 0
        while i < 3 {
            t.run(fmt::sprintf("%v", i), function(mutable t: &testing::T) {
                let chosen = t.common.name() == *test_panic_test
                if chosen and *test_panic_cleanup {
                    t.common.cleanup(function() {
                        fmt::printf("ran middle cleanup %d\n", i)
                        if *test_panic_cleanup_panic == "middle" {
                            panic("middle cleanup")
                        }
                    })
                }
                if chosen and *test_panic_parallel {
                    t.parallel()
                }
                t.common.log(t.common.name())
                t.common.output().write(t.common.name() as [byte])
                if chosen {
                    if *test_panic_cleanup {
                        t.common.cleanup(function() {
                            fmt::printf("ran inner cleanup %d\n", i)
                            if *test_panic_cleanup_panic == "inner" {
                                panic("inner cleanup")
                            }
                        })
                    }
                    panic("panic")
                }
            })
            i += 1
        }
    }
}

export function test_more_panic(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    let test_cases: [struct { desc: string, flags: [string], want: string }] = [struct { desc: string, flags: [string], want: string } { desc: "Issue 48502: call runtime.Goexit in t.Cleanup after panic", flags: ["-test.run=^TestGoexitInCleanupAfterPanicHelper$"], want: "panic: die\n\tpanic: test executed panic(nil) or runtime.Goexit" }, struct { desc: string, flags: [string], want: string } { desc: "Issue 48515: call t.Run in t.Cleanup should trigger panic", flags: ["-test.run=^TestCallRunInCleanupHelper$"], want: "panic: testing: t.Run called during t.Cleanup" }]
    for tc in test_cases {
        let mutable cmd = exec::command(testenv::executable(t), tc.flags...)
        cmd.env = os::environ().appending("GO_WANT_HELPER_PROCESS=1")
        let (b, _) = cmd.combined_output()
        let got = b as string
        let want = tc.want
        let re = make_regexp(want)
        {
            let (ok, err) = regexp::match_string(re, got)
            if not ok or err != nil {
                t.common.errorf("output:\ngot:\n%s\nwant:\n%s", got, want)
            }
        }
    }
}

export function test_call_run_in_cleanup_helper(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "1" {
        return
    }
    t.common.cleanup(function() {
        t.run("in-cleanup", function(mutable t: &testing::T) {
            t.common.log("must not be executed")
        })
    })
}

export function test_goexit_in_cleanup_after_panic_helper(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "1" {
        return
    }
    t.common.cleanup(function() {
        runtime::goexit()
    })
    t.parallel()
    panic("die")
}
