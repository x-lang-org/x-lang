// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import internal.synctest
import testing
import time

export function test_race_synctest_goroutines_exit(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable x = 0
        _ = x
        let mutable f = function() {
            x = 1
        }
        concurrently { f() }
        concurrently { f() }
    })
}

export function test_no_race_synctest_goroutines_exit(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable x = 0
        _ = x
        let mutable f = function() {
            x = 1
        }
        concurrently { f() }
        synctest::wait_()
        concurrently { f() }
    })
}

export function test_race_synctest_goroutines_recv(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable x = 0
        _ = x
        let mutable ch = Channel<struct {}>::new()
        let mutable f = function() {
            x = 1
            ch.receive()
        }
        concurrently { f() }
        concurrently { f() }
        close(ch)
    })
}

export function test_race_synctest_goroutines_unblocked(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable x = 0
        _ = x
        let mutable ch = Channel<struct {}>::new()
        let mutable f = function() {
            ch.receive()
            x = 1
        }
        concurrently { f() }
        concurrently { f() }
        close(ch)
    })
}

export function test_race_synctest_goroutines_sleep(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable x = 0
        _ = x
        concurrently { function() {
                time::sleep(1 * time::SECOND)
                x = 1
                time::sleep(2 * time::SECOND)
            }() }
        concurrently { function() {
                time::sleep(2 * time::SECOND)
                x = 1
                time::sleep(1 * time::SECOND)
            }() }
        time::sleep(5 * time::SECOND)
    })
}

export function test_race_synctest_timers(mutable t: &testing::T) {
    synctest::run(function() {
        let mutable x = 0
        _ = x
        let mutable f = function() {
            x = 1
        }
        time::after_func(1 * time::SECOND, f)
        time::after_func(2 * time::SECOND, f)
        time::sleep(5 * time::SECOND)
    })
}
