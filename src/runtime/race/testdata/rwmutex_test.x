// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import sync
import testing
import time

export function test_race_mutex_rw_mutex(mutable t: &testing::T) {
    let mutable mu1: sync::Mutex = sync::Mutex {}
    let mutable mu2: sync::RWMutex = sync::RWMutex {}
    let mutable x: int16 = 0
    _ = x
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            mu1.lock()
            defer mu1.unlock()
            x = 1
            ch.send(true)
        }() }
    concurrently { function() {
            mu2.lock()
            x = 2
            mu2.unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_no_race_rw_mutex(mutable t: &testing::T) {
    let mutable mu: sync::RWMutex = sync::RWMutex {}
    let (mutable x, mutable y) = (0, 1)
    _ = y
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            mu.lock()
            defer mu.unlock()
            x = 2
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            y = x
            mu.r_unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_race_rw_mutex_multiple_readers(mutable t: &testing::T) {
    let mutable mu: sync::RWMutex = sync::RWMutex {}
    let (mutable x, mutable y) = (0, 1)
    let mutable ch = Channel<boolean>::new(4)
    concurrently { function() {
            mu.lock()
            defer mu.unlock()
            x = 2
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            y = x + 1
            mu.r_unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            y = x + 2
            mu.r_unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            y = x + 3
            mu.r_unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
    ch.receive()
    ch.receive()
    _ = y
}

export function test_no_race_rw_mutex_multiple_readers(mutable t: &testing::T) {
    let mutable mu: sync::RWMutex = sync::RWMutex {}
    let mutable x = (0 as int64)
    let mutable ch = Channel<boolean>::new(4)
    concurrently { function() {
            mu.lock()
            defer mu.unlock()
            x = 2
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            let mutable y = x + 1
            _ = y
            mu.r_unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            let mutable y_1 = x + 2
            _ = y_1
            mu.r_unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            mu.r_lock()
            let mutable y_2 = x + 3
            _ = y_2
            mu.r_unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
    ch.receive()
    ch.receive()
}

export function test_no_race_rw_mutex_transitive(mutable t: &testing::T) {
    let mutable mu: sync::RWMutex = sync::RWMutex {}
    let mutable x = (0 as int64)
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            mu.r_lock()
            _ = x
            mu.r_unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            time::sleep(1e7)
            mu.r_lock()
            _ = x
            mu.r_unlock()
            ch.send(true)
        }() }
    time::sleep(2e7)
    mu.lock()
    x = 42
    mu.unlock()
    ch.receive()
    ch.receive()
}
