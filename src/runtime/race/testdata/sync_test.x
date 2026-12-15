// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module race_test

import sync
import testing
import time

export function test_no_race_cond(mutable t: &testing::T) {
    let mutable x = 0
    _ = x
    let mutable condition = 0
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable cond = sync::new_cond(&mu)
    concurrently { function() {
            x = 1
            mu.lock()
            condition = 1
            cond.signal()
            mu.unlock()
        }() }
    mu.lock()
    while condition != 1 {
        cond.wait()
    }
    mu.unlock()
    x = 2
}

export function test_race_cond(mutable t: &testing::T) {
    let mutable done = Channel<boolean>::new()
    let mutable mu: sync::Mutex = sync::Mutex {}
    let mutable cond = sync::new_cond(&mu)
    let mutable x = 0
    _ = x
    let mutable condition = 0
    concurrently { function() {
            time::sleep(10 * time::MILLISECOND)
            x = 1
            mu.lock()
            condition = 1
            cond.signal()
            mu.unlock()
            time::sleep(10 * time::MILLISECOND)
            mu.lock()
            x = 3
            mu.unlock()
            done.send(true)
        }() }
    mu.lock()
    while condition != 1 {
        cond.wait()
    }
    mu.unlock()
    x = 2
    done.receive()
}

// We do not currently automatically
// parse this test. It is intended that the creation
// stack is observed manually not to contain
// off-by-one errors
export function test_race_announce_threads(mutable t: &testing::T) {
    const N = 7
    let mutable all_done = Channel<boolean>::new(N)
    let mutable x: integer = 0
    _ = x
    let mutable f: () -> unit = nil
    let mutable g: () -> unit = nil
    let mutable h: () -> unit = nil
    f = function() {
        x = 1
        concurrently { g() }
        concurrently { function() {
                x = 1
                all_done.send(true)
            }() }
        x = 2
        all_done.send(true)
    }
    g = function() {
        {
            let mutable i = 0
            while i < 2 {
                concurrently { function() {
                        x = 1
                        all_done.send(true)
                    }() }
                all_done.send(true)
                i += 1
            }
        }
    }
    h = function() {
        x = 1
        x = 2
        concurrently { f() }
        all_done.send(true)
    }
    concurrently { h() }
    {
        let mutable i_1 = 0
        while i_1 < N {
            all_done.receive()
            i_1 += 1
        }
    }
}

export function test_no_race_after_func1(mutable t: &testing::T) {
    let mutable i = 2
    let mutable c = Channel<boolean>::new()
    let mutable f: () -> unit = nil
    f = function() {
        i -= 1
        if i >= 0 {
            time::after_func(0, f)
        } else {
            c.send(true)
        }
    }
    time::after_func(0, f)
    c.receive()
}

export function test_no_race_after_func2(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable timer = time::after_func(10, function() {
        x = 1
    })
    defer timer.stop()
}

export function test_no_race_after_func3(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(1)
    let mutable x = 0
    _ = x
    time::after_func(1e7, function() {
        x = 1
        c.send(true)
    })
    c.receive()
}

export function test_race_after_func3(mutable t: &testing::T) {
    let mutable c = Channel<boolean>::new(2)
    let mutable x = 0
    _ = x
    time::after_func(1e7, function() {
        x = 1
        c.send(true)
    })
    time::after_func(2e7, function() {
        x = 2
        c.send(true)
    })
    c.receive()
    c.receive()
}

// This test's output is intended to be
// observed manually. One should check
// that goroutine creation stack is
// comprehensible.
export function test_race_goroutine_creation_stack(mutable t: &testing::T) {
    let mutable x: integer = 0
    _ = x
    let mutable ch = Channel<boolean>::new(1)
    let mutable f1 = function() {
        x = 1
        ch.send(true)
    }
    let mutable f2 = function() {
        concurrently { f1() }
    }
    let mutable f3 = function() {
        concurrently { f2() }
    }
    let mutable f4 = function() {
        concurrently { f3() }
    }
    concurrently { f4() }
    x = 2
    ch.receive()
}

// A nil pointer in a mutex method call should not
// corrupt the race detector state.
// Used to hang indefinitely.
export function test_no_race_nil_mutex_crash(mutable t: &testing::T) {
    let mutable mutex: sync::Mutex = sync::Mutex {}
    let mutable panics = 0
    defer function() {
        {
            let mutable x = recover()
            if x != nil {
                mutex.lock()
                panics += 1
                mutex.unlock()
            } else {
                panic("no panic")
            }
        }
    }()
    let mutable othermutex: &sync::RWMutex = nil
    othermutex.r_lock()
}
