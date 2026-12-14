// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sync provides basic synchronization primitives such as mutual
// exclusion locks to internal packages (including ones that depend on sync).
//
// Tests are defined in package [sync].

// Translated from go1.27.5 src/internal/sync/mutex.go
module sync

import internal.race
import sync.atomic
import unsafe

// A Mutex is a mutual exclusion lock.
// See package [sync.Mutex] documentation.
export struct Mutex {
    state: int32,
    sema: uint32,
}

const MUTEX_LOCKED = 1

const MUTEX_WOKEN = 2

const MUTEX_STARVING = 4

const MUTEX_WAITER_SHIFT = 3

// Mutex fairness.
// Mutex can be in 2 modes of operations: normal and starvation.
// In normal mode waiters are queued in FIFO order, but a woken up waiter
// does not own the mutex and competes with new arriving tasks over
// the ownership. New arriving tasks have an advantage -- they are
// already running on CPU and there can be lots of them, so a woken up
// waiter has good chances of losing. In such case it is queued at front
// of the wait queue. If a waiter fails to acquire the mutex for more than 1ms,
// it switches mutex to the starvation mode.
// In starvation mode ownership of the mutex is directly handed off from
// the unlocking task to the waiter at the front of the queue.
// New arriving tasks don't try to acquire the mutex even if it appears
// to be unlocked, and don't try to spin. Instead they queue themselves at
// the tail of the wait queue.
// If a waiter receives ownership of the mutex and sees that either
// (1) it is the last waiter in the queue, or (2) it waited for less than 1 ms,
// it switches mutex back to normal operation mode.
// Normal mode has considerably better performance as a task can acquire
// a mutex several times in a row even if there are blocked waiters.
// Starvation mode is important to prevent pathological cases of tail latency.
const STARVATION_THRESHOLD_NS = 1e6

// Mutex.lock locks m.
// See package [sync.Mutex] documentation.
export function (mutable m: &Mutex).lock() {
    if atomic::compare_and_swap_int32(&m.state, 0, MUTEX_LOCKED) {
        if race::ENABLED {
            race::acquire(m as unsafe::Pointer)
        }
        return
    }
    m.lock_slow()
}

// Mutex.try_lock tries to lock m and reports whether it succeeded.
// See package [sync.Mutex] documentation.
export function (mutable m: &Mutex).try_lock() -> boolean {
    let old = m.state
    if old & (MUTEX_LOCKED | MUTEX_STARVING) != 0 {
        return false
    }
    if not atomic::compare_and_swap_int32(&m.state, old, old | MUTEX_LOCKED) {
        return false
    }
    if race::ENABLED {
        race::acquire(m as unsafe::Pointer)
    }
    return true
}

function (mutable m: &Mutex).lock_slow() {
    let mutable wait_start_time: int64 = 0
    let mutable starving = false
    let mutable awoke = false
    let mutable iter = 0
    let mutable old = m.state
    loop {
        if old & (MUTEX_LOCKED | MUTEX_STARVING) == MUTEX_LOCKED and runtime_can_spin(iter) {
            if not awoke and old & MUTEX_WOKEN == 0 and old >> MUTEX_WAITER_SHIFT != 0 and atomic::compare_and_swap_int32(&m.state, old, old | MUTEX_WOKEN) {
                awoke = true
            }
            runtime_do_spin()
            iter += 1
            old = m.state
            continue
        }
        let mutable new = old
        if old & MUTEX_STARVING == 0 {
            new |= MUTEX_LOCKED
        }
        if old & (MUTEX_LOCKED | MUTEX_STARVING) != 0 {
            new += 1 << MUTEX_WAITER_SHIFT
        }
        if starving and old & MUTEX_LOCKED != 0 {
            new |= MUTEX_STARVING
        }
        if awoke {
            if new & MUTEX_WOKEN == 0 {
                throw("sync: inconsistent mutex state")
            }
            new &= ~MUTEX_WOKEN
        }
        if atomic::compare_and_swap_int32(&m.state, old, new) {
            if old & (MUTEX_LOCKED | MUTEX_STARVING) == 0 {
                break
            }
            let queue_lifo = wait_start_time != 0
            if wait_start_time == 0 {
                wait_start_time = runtime_nanotime()
            }
            runtime_semacquire_mutex(&m.sema, queue_lifo, 2)
            starving = starving or runtime_nanotime() - wait_start_time > STARVATION_THRESHOLD_NS
            old = m.state
            if old & MUTEX_STARVING != 0 {
                if old & (MUTEX_LOCKED | MUTEX_WOKEN) != 0 or old >> MUTEX_WAITER_SHIFT == 0 {
                    throw("sync: inconsistent mutex state")
                }
                let mutable delta = (MUTEX_LOCKED - (1 << MUTEX_WAITER_SHIFT)) as int32
                if not starving or old >> MUTEX_WAITER_SHIFT == 1 {
                    delta -= MUTEX_STARVING
                }
                atomic::add_int32(&m.state, delta)
                break
            }
            awoke = true
            iter = 0
        } else {
            old = m.state
        }
    }
    if race::ENABLED {
        race::acquire(m as unsafe::Pointer)
    }
}

// Mutex.unlock unlocks m.
// See package [sync.Mutex] documentation.
export function (mutable m: &Mutex).unlock() {
    if race::ENABLED {
        _ = m.state
        race::release(m as unsafe::Pointer)
    }
    let new = atomic::add_int32(&m.state, -MUTEX_LOCKED)
    if new != 0 {
        m.unlock_slow(new)
    }
}

function (mutable m: &Mutex).unlock_slow(mutable new: int32) {
    if (new + MUTEX_LOCKED) & MUTEX_LOCKED == 0 {
        fatal("sync: unlock of unlocked mutex")
    }
    if new & MUTEX_STARVING == 0 {
        let mutable old = new
        loop {
            if old >> MUTEX_WAITER_SHIFT == 0 or old & (MUTEX_LOCKED | MUTEX_WOKEN | MUTEX_STARVING) != 0 {
                return
            }
            new = (old - (1 << MUTEX_WAITER_SHIFT)) | MUTEX_WOKEN
            if atomic::compare_and_swap_int32(&m.state, old, new) {
                runtime_semrelease(&m.sema, false, 2)
                return
            }
            old = m.state
        }
    } else {
        runtime_semrelease(&m.sema, true, 2)
    }
}
