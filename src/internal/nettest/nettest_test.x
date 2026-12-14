// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/nettest/nettest_test.go
module nettest_test

import errors
import internal.nettest
import net
import os
import sync.atomic
import testing
import testing.synctest
import time

function synctest_subtest(mutable t: &testing::T, name: string, f: (&testing::T) -> unit) {
    t.run(name, function(t: &testing::T) {
        synctest::test(t, function(t: &testing::T) {
            f(t)
        })
    })
}

// A deadlineTest describes an operation which blocks until a deadline,
// and a separate operation which unblocks it.
struct DeadlineTest {
    what: string,
    block: () -> Error,
    unblock: () -> unit,
    set_deadline: (time::Duration) -> unit,
}

// test_deadline tests a variety of scenarios involving deadlines.
function test_deadline(t: &testing::T, setup: () -> DeadlineTest) {
    synctest_subtest(t, "no deadline", function(mutable t: &testing::T) {
        let test = setup()
        test.unblock()
        synctest::wait()
        {
            let err = test.block()
            if errors::is(err, os::err_deadline_exceeded) {
                t.common.errorf("%v: %v, want not deadline exceeded", test.what, err)
            }
        }
    })
    synctest_subtest(t, "unblock before setdeadline", function(mutable t: &testing::T) {
        let test = setup()
        test.unblock()
        synctest::wait()
        test.set_deadline(5 * time::SECOND)
        {
            let err = test.block()
            if errors::is(err, os::err_deadline_exceeded) {
                t.common.errorf("%v: %v, want not deadline exceeded", test.what, err)
            }
        }
    })
    synctest_subtest(t, "unblock after blocking", function(mutable t: &testing::T) {
        let test = setup()
        test.set_deadline(5 * time::SECOND)
        let mutable done: boolean = false
        concurrently { function() {
            {
                let err = test.block()
                if errors::is(err, os::err_deadline_exceeded) {
                    t.common.errorf("%v: %v, want not deadline exceeded", test.what, err)
                }
            }
            done = true
        }() }
        synctest::wait()
        if done {
            t.common.fatalf("%v: unexpectedly returned before unblocking", test.what)
        }
        test.unblock()
        synctest::wait()
        if not done {
            t.common.fatalf("%v: did not return after unblocking", test.what)
        }
    })
    synctest_subtest(t, "deadline expires", function(mutable t: &testing::T) {
        let test = setup()
        let start = time::now()
        const DELAY = 5 * time::SECOND
        test.set_deadline(DELAY)
        let mutable done = atomic::Bool {}
        concurrently { function() {
            {
                let err = test.block()
                if not errors::is(err, os::err_deadline_exceeded) {
                    t.common.errorf("%v: %v, want os.ErrDeadlineExceeded", test.what, err)
                }
            }
            {
                let got = time::since(start)
                let want = DELAY
                if got != want {
                    t.common.errorf("%v: returned after %v, want %v", test.what, got, want)
                }
            }
            done.store(true)
        }() }
        synctest::wait()
        if done.load() {
            t.common.fatalf("%v: unexpectedly returned before unblocking", test.what)
        }
        time::sleep(DELAY)
        synctest::wait()
        if not done.load() {
            t.common.fatalf("%v: did not return after deadline", test.what)
        }
    })
    synctest_subtest(t, "deadline already expired", function(mutable t: &testing::T) {
        let test = setup()
        test.set_deadline(-1 * time::SECOND)
        test.unblock()
        synctest::wait()
        {
            let err = test.block()
            if not errors::is(err, os::err_deadline_exceeded) {
                t.common.errorf("%v: %v, want os.ErrDeadlineExceeded", test.what, err)
            }
        }
    })
    synctest_subtest(t, "reduce deadline after blocking", function(mutable t: &testing::T) {
        let test = setup()
        test.set_deadline(5 * time::SECOND)
        let mutable done: boolean = false
        concurrently { function() {
            {
                let err = test.block()
                if not errors::is(err, os::err_deadline_exceeded) {
                    t.common.errorf("%v: %v, want os.ErrDeadlineExceeded", test.what, err)
                }
            }
            done = true
        }() }
        synctest::wait()
        if done {
            t.common.fatalf("%v: unexpectedly returned before reducing deadline", test.what)
        }
        test.set_deadline(-1 * time::SECOND)
        synctest::wait()
        if not done {
            t.common.fatalf("%v: did not return after deadline", test.what)
        }
    })
}
