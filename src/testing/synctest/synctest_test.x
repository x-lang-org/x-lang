// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/synctest/synctest_test.go
module synctest_test

import fmt
import internal.testenv
import os
import regexp
import testing
import testing.synctest
import time

export function test_success(t: &testing::T) {
    synctest::test(t, function(t: &testing::T) {
    })
}

export function test_fatal(t: &testing::T) {
    run_test(t, nil, function() {
        synctest::test(t, function(mutable t: &testing::T) {
            t.common.fatal("fatal")
        })
    }, "^--- FAIL: TestFatal.*\n    synctest_test.go:.* fatal\nFAIL\n$")
}

export function test_error(t: &testing::T) {
    run_test(t, nil, function() {
        synctest::test(t, function(mutable t: &testing::T) {
            t.common.error("error")
        })
    }, "^--- FAIL: TestError.*\n    synctest_test.go:.* error\nFAIL\n$")
}

export function test_verbose_error(t: &testing::T) {
    run_test(t, ["-test.v"], function() {
        synctest::test(t, function(mutable t: &testing::T) {
            t.common.error("error")
        })
    }, "^=== RUN   TestVerboseError\n    synctest_test.go:.* error\n--- FAIL: TestVerboseError.*\nFAIL\n$")
}

export function test_skip(t: &testing::T) {
    run_test(t, nil, function() {
        synctest::test(t, function(mutable t: &testing::T) {
            t.common.skip("skip")
        })
    }, "^PASS\n$")
}

export function test_verbose_skip(t: &testing::T) {
    run_test(t, ["-test.v"], function() {
        synctest::test(t, function(mutable t: &testing::T) {
            t.common.skip("skip")
        })
    }, "^=== RUN   TestVerboseSkip\n    synctest_test.go:.* skip\n--- PASS: TestVerboseSkip.*\nPASS\n$")
}

export function test_cleanup(mutable t: &testing::T) {
    let mutable done = false
    synctest::test(t, function(mutable t: &testing::T) {
        let ch = Channel<struct {}>::new()
        t.common.cleanup(function() {
            ch.close()
        })
        concurrently { function() {
            ch.receive()
            done = true
        }() }
    })
    if not done {
        t.common.fatalf("background goroutine did not return")
    }
}

export function test_context(mutable t: &testing::T) {
    let mutable state = "not started"
    synctest::test(t, function(mutable t: &testing::T) {
        concurrently { function() {
            state = "waiting on context"
            t.common.context().done().receive()
            state = "done"
        }() }
        synctest::wait()
        {
            let got = state
            let want = "waiting on context"
            if got != want {
                t.common.fatalf("state = %q, want %q", got, want)
            }
        }
    })
    {
        let got = state
        let want = "done"
        if got != want {
            t.common.fatalf("state = %q, want %q", got, want)
        }
    }
}

export function test_deadline(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        defer want_panic(t, "testing: t.Deadline called inside synctest bubble")
        (_, _) = t.deadline()
    })
}

export function test_parallel(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        defer want_panic(t, "testing: t.Parallel called inside synctest bubble")
        t.parallel()
    })
}

export function test_run(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        defer want_panic(t, "testing: t.Run called inside synctest bubble")
        t.run("subtest", function(t: &testing::T) {
        })
    })
}

export function test_helper(t: &testing::T) {
    run_test(t, ["-test.v"], function() {
        synctest::test(t, function(t: &testing::T) {
            helper_log(t, "log in helper")
        })
    }, "^=== RUN   TestHelper\n    synctest_test.go:.* log in helper\n--- PASS: TestHelper.*\nPASS\n$")
}

function want_panic(mutable t: &testing::T, want: string) {
    {
        let e = recover()
        if e != nil {
            {
                let got = fmt::sprint(e)
                if got != want {
                    t.common.errorf("got panic message %q, want %q", got, want)
                }
            }
        } else {
            t.common.errorf("got no panic, want one")
        }
    }
}

function run_test(mutable t: &testing::T, args: [string], f: () -> unit, pattern: string) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        f()
        return
    }
    t.common.helper()
    let mutable re = regexp::must_compile(pattern)
    testenv::must_have_exec(t)
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + regexp::quote_meta(t.common.name()) + "$", "-test.count=1")
    cmd.args = cmd.args.extend(args)
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    let (out, _) = cmd.combined_output()
    if not re.match(out) {
        t.common.errorf("got output:\n%s\nwant matching:\n%s", out, pattern)
    }
}

export function test_now(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        {
            let got = time::now()
            let want = time::date(2000, time::JANUARY, 1, 0, 0, 0, 0, time::utc)
            if not got.equal(want) {
                t.common.errorf("time.Now() = %v, want %v", got, want)
            }
        }
    })
}

export function test_synctest_timer_race_ctx_crash(mutable t: &testing::T) {
    for _ in 0..<20 {
        t.run("", function(t: &testing::T) {
            synctest::test(t, function(t: &testing::T) {
                for _ in 0..<100 {
                    time::after_func(1 * time::SECOND, function() {
                        time::after_func(0, function() {
                        })
                    })
                }
                time::sleep(2 * time::SECOND)
            })
        })
    }
}
