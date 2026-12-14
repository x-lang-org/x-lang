// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/poll/fd_mutex_test.go
module poll_test

import internal.poll as .
import math.rand
import runtime
import strings
import testing
import time
import unsafe as _

//go:linkname test_mutex_lock internal/poll.TestMutexLock
export function test_mutex_lock(mutable t: &testing::T) {
    let mu: XFDMutex = any::zero()
    if not mu.incref() {
        t.fatal("broken")
    }
    if mu.decref() {
        t.fatal("broken")
    }
    if not mu.rw_lock(true) {
        t.fatal("broken")
    }
    if mu.rw_unlock(true) {
        t.fatal("broken")
    }
    if not mu.rw_lock(false) {
        t.fatal("broken")
    }
    if mu.rw_unlock(false) {
        t.fatal("broken")
    }
}

//go:linkname test_mutex_close internal/poll.TestMutexClose
export function test_mutex_close(mutable t: &testing::T) {
    let mu: XFDMutex = any::zero()
    if not mu.incref_and_close() {
        t.fatal("broken")
    }
    if mu.incref() {
        t.fatal("broken")
    }
    if mu.rw_lock(true) {
        t.fatal("broken")
    }
    if mu.rw_lock(false) {
        t.fatal("broken")
    }
    if mu.incref_and_close() {
        t.fatal("broken")
    }
}

//go:linkname test_mutex_close_unblock internal/poll.TestMutexCloseUnblock
export function test_mutex_close_unblock(mutable t: &testing::T) {
    let c = Channel<boolean>::new(4)
    let mu: XFDMutex = any::zero()
    mu.rw_lock(true)
    {
        let mutable i = 0
        while i < 4 {
            concurrently { function() {
                if mu.rw_lock(true) {
                    t.error("broken")
                    return
                }
                c.send(true)
            }() }
            i += 1
        }
    }
    time::sleep(time::MILLISECOND)
    wait race {
        c.receive() => {
            t.fatal("broken")
        }
        _ => {
        }
    }
    mu.incref_and_close()
    {
        let mutable i = 0
        while i < 4 {
            wait race {
                c.receive() => {
                }
                time::after(10 * time::SECOND).receive() => {
                    t.fatal("broken")
                }
            }
            i += 1
        }
    }
    if mu.decref() {
        t.fatal("broken")
    }
    if not mu.rw_unlock(true) {
        t.fatal("broken")
    }
}

//go:linkname test_mutex_panic internal/poll.TestMutexPanic
export function test_mutex_panic(mutable t: &testing::T) {
    let ensure_panics = function(f: () -> unit) {
        defer function() {
            if recover() == nil {
                t.fatal("does not panic")
            }
        }()
        f()
    }
    let mu: XFDMutex = any::zero()
    ensure_panics(function() {
        mu.decref()
    })
    ensure_panics(function() {
        mu.rw_unlock(true)
    })
    ensure_panics(function() {
        mu.rw_unlock(false)
    })
    ensure_panics(function() {
        mu.incref()
        mu.decref()
        mu.decref()
    })
    ensure_panics(function() {
        mu.rw_lock(true)
        mu.rw_unlock(true)
        mu.rw_unlock(true)
    })
    ensure_panics(function() {
        mu.rw_lock(false)
        mu.rw_unlock(false)
        mu.rw_unlock(false)
    })
    mu.incref()
    mu.decref()
    mu.rw_lock(true)
    mu.rw_unlock(true)
    mu.rw_lock(false)
    mu.rw_unlock(false)
}

//go:linkname test_mutex_overflow_panic internal/poll.TestMutexOverflowPanic
export function test_mutex_overflow_panic(mutable t: &testing::T) {
    defer function() {
        let r = recover()
        if r == nil {
            t.fatal("did not panic")
        }
        let (msg, ok) = try_as<string>(r)
        if not ok {
            t.fatalf("unexpected panic type %T", r)
        }
        if not strings::contains(msg, "too many") or strings::contains(msg, "inconsistent") {
            t.fatalf("wrong panic message %q", msg)
        }
    }()
    let mu1: XFDMutex = any::zero()
    {
        let mutable i = 0
        while i < 1 << 21 {
            mu1.incref()
            i += 1
        }
    }
}

//go:linkname test_mutex_stress internal/poll.TestMutexStress
export function test_mutex_stress(mutable t: &testing::T) {
    let mutable p_1 = 8
    let mutable n = 1e6 as integer
    if testing::short() {
        p_1 = 4
        n = 1e4
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(p_1))
    let done = Channel<boolean>::new(p_1)
    let mu: XFDMutex = any::zero()
    let mutable read_state: [uint64; 2] = ([uint64; 2])::zero()
    let mutable write_state: [uint64; 2] = ([uint64; 2])::zero()
    {
        let mutable p = 0
        while p < p_1 {
            concurrently { function() {
                defer function() {
                    done.send(not t.failed())
                }()
                let mutable r = rand::new(rand::new_source(rand::int63()))
                {
                    let mutable i = 0
                    while i < n {
                        when r.intn(3) is {
                            0 => {
                                if not mu.incref() {
                                    t.error("broken")
                                    return
                                }
                                if mu.decref() {
                                    t.error("broken")
                                    return
                                }
                            }
                            1 => {
                                if not mu.rw_lock(true) {
                                    t.error("broken")
                                    return
                                }
                                if read_state[0] != read_state[1] {
                                    t.error("broken")
                                    return
                                }
                                read_state[0] += 1
                                read_state[1] += 1
                                if mu.rw_unlock(true) {
                                    t.error("broken")
                                    return
                                }
                            }
                            2 => {
                                if not mu.rw_lock(false) {
                                    t.error("broken")
                                    return
                                }
                                if write_state[0] != write_state[1] {
                                    t.error("broken")
                                    return
                                }
                                write_state[0] += 1
                                write_state[1] += 1
                                if mu.rw_unlock(false) {
                                    t.error("broken")
                                    return
                                }
                            }
                        }
                        i += 1
                    }
                }
            }() }
            p += 1
        }
    }
    {
        let mutable p = 0
        while p < p_1 {
            if not (done.receive()) {
                t.fail_now()
            }
            p += 1
        }
    }
    if not mu.incref_and_close() {
        t.fatal("broken")
    }
    if not mu.decref() {
        t.fatal("broken")
    }
}
