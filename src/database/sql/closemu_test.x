// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/database/sql/closemu_test.go
module sql

import runtime
import testing
import testing.synctest
import time

export function test_closing_mutex(t: &testing::T) {
    let start = function(t: &testing::T, f: () -> unit) -> () -> boolean {
        let mutable done = false
        concurrently { function() {
            f()
            done = true
        }() }
        return function() -> boolean {
            synctest::wait()
            return done
        }
    }
    synctest::test(t, function(mutable t: &testing::T) {
        let mutable m = ClosingMutex {}
        m.r_lock()
        m.r_lock()
        m.r_unlock()
        m.r_unlock()
        m.r_lock()
        let lock1_done = start(t, m.lock)
        if lock1_done() {
            t.common.fatalf("m.Lock(): succeeded on RLocked mutex")
        }
        m.r_lock()
        m.r_unlock()
        if lock1_done() {
            t.common.fatalf("m.Lock(): succeeded after one RUnlock, one RLock remains")
        }
        m.r_unlock()
        if not lock1_done() {
            t.common.fatalf("m.Lock(): still blocking after all RUnlocks")
        }
        m.unlock()
        m.lock()
        let rlock1_done = start(t, m.r_lock)
        let rlock2_done = start(t, m.r_lock)
        if rlock1_done() or rlock2_done() {
            t.common.fatalf("m.RLock(): succeeded on Locked mutex")
        }
        m.unlock()
        if not rlock1_done() or not rlock2_done() {
            t.common.fatalf("m.RLock(): succeeded on Locked mutex")
        }
        m.r_unlock()
        m.r_unlock()
        m.lock()
        let lock2_done = start(t, m.lock)
        if lock2_done() {
            t.common.fatalf("m.Lock(): succeeded on Locked mutex")
        }
        m.unlock()
        if not lock2_done() {
            t.common.fatalf("m.Lock(): still blocking after Unlock")
        }
        m.unlock()
        m.r_lock()
        let lock3_done = start(t, m.lock)
        if lock3_done() {
            t.common.fatalf("m.Lock(): succeeded on RLocked mutex")
        }
        m.r_lock()
        m.r_unlock()
        m.r_unlock()
        if not lock3_done() {
            t.common.fatalf("m.Lock(): still blocking after RUnlock")
        }
        m.unlock()
    })
}

export function test_closing_mutex_lock_starvation(t: &testing::T) {
    synctest::test(t, function(mutable t: &testing::T) {
        for _ in 0..<100 {
            let mutable m = ClosingMutex {}
            m.r_lock()
            let mutable locked = false
            concurrently { function() {
                m.lock()
                locked = true
                m.unlock()
            }() }
            synctest::wait()
            if locked {
                t.common.errorf("lock acquired while mutex is rlocked")
            }
            m.r_lock()
            m.r_unlock()
            if locked {
                t.common.errorf("lock acquired while mutex is double-rlocked")
            }
            m.r_unlock()
            m.r_lock()
            if not locked {
                t.common.errorf("lock not acquired when rlock dropped")
            }
            m.r_unlock()
        }
    })
}

export function test_closing_mutex_lock_r_lock_race(mutable t: &testing::T) {
    let old_procs = runtime::gomaxprocs(2)
    defer runtime::gomaxprocs(old_procs)
    let mutable m = ClosingMutex {}
    let done = Channel<struct {}>::new()
    concurrently { function() {
        defer done.close()
        for _ in 0..<10_000 {
            m.lock()
            m.unlock()
        }
    }() }
    for _ in 0..<100_000 {
        wait race {
            done.receive() => {
                return
            }
            _ => {
            }
        }
        if m.try_r_lock() {
            m.r_unlock()
        }
        runtime::gosched()
    }
    wait race {
        done.receive() => {
        }
        time::after(time::MINUTE).receive() => {
            {
                let state = m.state.load()
                if state == 1 {
                    t.common.fatalf("Lock left the mutex in state 1 with no reader to wake the writer")
                }
            }
            t.common.fatalf("Lock did not complete within one minute; mutex state is %v", m.state.load())
        }
    }
}

export function test_closing_mutex_panics(mutable t: &testing::T) {
    for test in [struct { name: string, f: () -> unit } { name: "double RUnlock", f: function() {
        let mutable m = ClosingMutex {}
        m.r_lock()
        m.r_unlock()
        m.r_unlock()
    } }, struct { name: string, f: () -> unit } { name: "double Unlock", f: function() {
        let mutable m = ClosingMutex {}
        m.lock()
        m.unlock()
        m.unlock()
    } }] {
        let mutable got: any = nil
        function() {
            defer function() {
                got = recover()
            }()
            test.f()
        }()
        if got == nil {
            t.common.errorf("no panic, want one")
        }
    }
}
