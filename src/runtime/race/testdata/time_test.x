// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import testing
import time

export function test_no_race_after_func(_: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
        v = 1
        c.send(0)
    }
    v = 2
    time::after_func(1, f)
    c.receive()
    v = 3
}

export function test_no_race_after_func_reset(_: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
        v = 1
        c.send(0)
    }
    let mutable t = time::after_func(time::HOUR, f)
    t.stop()
    v = 2
    t.reset(1)
    c.receive()
    v = 3
}

export function test_no_race_timer(_: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
        v = 1
        c.send(0)
    }
    v = 2
    let mutable t = time::new_timer(1)
    concurrently { function() {
            t.c.receive()
            f()
        }() }
    c.receive()
    v = 3
}

export function test_no_race_timer_reset(_: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
        v = 1
        c.send(0)
    }
    let mutable t = time::new_timer(time::HOUR)
    concurrently { function() {
            t.c.receive()
            f()
        }() }
    t.stop()
    v = 2
    t.reset(1)
    c.receive()
    v = 3
}

export function test_no_race_ticker(_: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
        v = 1
        c.send(0)
    }
    v = 2
    let mutable t = time::new_ticker(1)
    concurrently { function() {
            t.c.receive()
            f()
        }() }
    c.receive()
    v = 3
}

export function test_no_race_ticker_reset(_: &testing::T) {
    let mutable v = 0
    _ = v
    let mutable c = Channel<integer>::new()
    let mutable f = function() {
        v = 1
        c.send(0)
    }
    let mutable t = time::new_ticker(time::HOUR)
    concurrently { function() {
            t.c.receive()
            f()
        }() }
    t.stop()
    v = 2
    t.reset(1)
    c.receive()
    v = 3
}
