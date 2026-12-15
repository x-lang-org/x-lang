// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/coro_test.x
module runtime_test

import internal.race
import internal.testenv
import runtime
import strings
import testing

export function test_coro_lock_os_thread(mutable t: &testing::T) {
    for test in (([string]) { "CoroLockOSThreadIterLock", "CoroLockOSThreadIterLockYield", "CoroLockOSThreadLock", "CoroLockOSThreadLockIterNested", "CoroLockOSThreadLockIterLock", "CoroLockOSThreadLockIterLockYield", "CoroLockOSThreadLockIterYieldNewG", "CoroLockOSThreadLockAfterPull", "CoroLockOSThreadStopLocked", "CoroLockOSThreadStopLockedIterNested" }) {
        t.run(test, function(t: &testing::T) {
            check_coro_test_prog_output(t, run_test_prog(t, "testprog", test))
        })
    }
}

export function test_coro_cx_callback(mutable t: &testing::T) {
    testenv::must_have_cx(t)
    if runtime::GOOS == "windows" {
        t.skip("coro cx callback tests not supported on Windows")
    }
    if runtime::GOOS == "freebsd" and race::ENABLED {
        t.skipf("race + cx freebsd not supported. See https://go.dev/issue/73788.")
    }
    for test in (([string]) { "CoroCxIterCallback", "CoroCxIterCallbackYield", "CoroCxCallback", "CoroCxCallbackIterNested", "CoroCxCallbackIterCallback", "CoroCxCallbackIterCallbackYield", "CoroCxCallbackAfterPull", "CoroCxStopCallback", "CoroCxStopCallbackIterNested" }) {
        t.run(test, function(t: &testing::T) {
            check_coro_test_prog_output(t, run_test_prog(t, "testprogcx", test))
        })
    }
}

function check_coro_test_prog_output(mutable t: &testing::T, output: string) {
    t.helper()
    let c = strings::split_n(output, "\n", 2)
    if c.length() == 1 {
        t.fatalf("expected at least one complete line in the output, got:\n%s", output)
    }
    let (expect, ok) = strings::cut_prefix(c[0], "expect: ")
    if not ok {
        t.fatalf("expected first line of output to start with \"expect: \", got: %q", c[0])
    }
    let rest = c[1]
    if expect == "OK" and rest != "OK\n" {
        t.fatalf("expected just 'OK' in the output, got:\n%s", rest)
    }
    if not strings::contains(rest, expect) {
        t.fatalf("expected %q in the output, got:\n%s", expect, rest)
    }
}
