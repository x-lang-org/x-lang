// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import sync
import testing
import time

export function test_no_race_mutex(mutable t: &testing::T) {
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable x: int16 = 0
    _ = x
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            mu.lock()
            defer mu.unlock()
            x = 1
            ch.send(true)
        }() }
    concurrently { function() {
            mu.lock()
            x = 2
            mu.unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_race_mutex(mutable t: &testing::T) {
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable x: int16 = 0
    _ = x
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            x = 1
            mu.lock()
            defer mu.unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            x = 2
            mu.lock()
            mu.unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_race_mutex2(mutable t: &testing::T) {
    let mutable mu1: sync::Mutex = sync::Mutex {}
    let mutable mu2: sync::Mutex = sync::Mutex {}
    let mutable x: int8 = 0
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

export function test_no_race_mutex_pure_happens_before(mutable t: &testing::T) {
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable x: int16 = 0
    _ = x
    let mutable written = false
    let mutable ch = Channel<boolean>::new(2)
    concurrently { function() {
            x = 1
            mu.lock()
            written = true
            mu.unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            time::sleep(100 * time::MICROSECOND)
            mu.lock()
            while not written {
                mu.unlock()
                time::sleep(100 * time::MICROSECOND)
                mu.lock()
            }
            mu.unlock()
            x = 1
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

export function test_no_race_mutex_semaphore(mutable t: &testing::T) {
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable ch = Channel<boolean>::new(2)
    let mutable x = 0
    _ = x
    mu.lock()
    concurrently { function() {
            x = 1
            mu.unlock()
            ch.send(true)
        }() }
    concurrently { function() {
            mu.lock()
            x = 2
            mu.unlock()
            ch.send(true)
        }() }
    ch.receive()
    ch.receive()
}

// from doc/go_mem.html
export function test_no_race_mutex_example_from_html(mutable t: &testing::T) {
    let mutable l: sync::Mutex = sync::Mutex {}
    let mutable a = ""
    l.lock()
    concurrently { function() {
            a = "hello, world"
            l.unlock()
        }() }
    l.lock()
    _ = a
}

export function test_race_mutex_overwrite(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable mu: sync::Mutex = sync::Mutex {}
    concurrently { function() {
            mu = sync::Mutex {}
            c.send(true)
        }() }
    mu.lock()
    c.receive()
}
