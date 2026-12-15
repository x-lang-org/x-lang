// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// GOMAXPROCS=10 go test

// X 0.0.2 — src/sync/rwmutex_test.x
module sync_test

import fmt
import runtime
import sync as .
import sync.atomic
import testing
import sync as sync_pkg

function parallel_reader(mutable m: &RWMutex, clocked: Channel<boolean>, cunlock: Channel<boolean>, cdone: Channel<boolean>) {
    m.r_lock()
    clocked.send(true)
    cunlock.receive()
    m.r_unlock()
    cdone.send(true)
}

function do_test_parallel_readers(num_readers: integer, gomaxprocs: integer) {
    runtime::gomaxprocs(gomaxprocs)
    let mutable m: RWMutex = sync_pkg::RWMutex {}
    let clocked = Channel<boolean>::new()
    let cunlock = Channel<boolean>::new()
    let cdone = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < num_readers {
            concurrently { parallel_reader(&m, clocked, cunlock, cdone) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < num_readers {
            clocked.receive()
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < num_readers {
            cunlock.send(true)
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < num_readers {
            cdone.receive()
            i += 1
        }
    }
}

export function test_parallel_readers(t: &testing::T) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(-1))
    do_test_parallel_readers(1, 4)
    do_test_parallel_readers(3, 4)
    do_test_parallel_readers(4, 2)
}

function reader(mutable rwm: &RWMutex, num_iterations: integer, activity: &int32, cdone: Channel<boolean>) {
    {
        let mutable i = 0
        while i < num_iterations {
            rwm.r_lock()
            let n = atomic::add_int32(activity, 1)
            if n < 1 or n >= 10000 {
                rwm.r_unlock()
                panic(fmt::sprintf("wlock(%d)\n", n))
            }
            {
                let mutable i = 0
                while i < 100 {
                    i += 1
                }
            }
            atomic::add_int32(activity, -1)
            rwm.r_unlock()
            i += 1
        }
    }
    cdone.send(true)
}

function writer(mutable rwm: &RWMutex, num_iterations: integer, activity: &int32, cdone: Channel<boolean>) {
    {
        let mutable i = 0
        while i < num_iterations {
            rwm.lock()
            let n = atomic::add_int32(activity, 10000)
            if n != 10000 {
                rwm.unlock()
                panic(fmt::sprintf("wlock(%d)\n", n))
            }
            {
                let mutable i = 0
                while i < 100 {
                    i += 1
                }
            }
            atomic::add_int32(activity, -10000)
            rwm.unlock()
            i += 1
        }
    }
    cdone.send(true)
}

export function hammer_rw_mutex(gomaxprocs: integer, num_readers: integer, num_iterations: integer) {
    runtime::gomaxprocs(gomaxprocs)
    let mutable activity: int32 = 0
    let mutable rwm: RWMutex = sync_pkg::RWMutex {}
    let cdone = Channel<boolean>::new()
    concurrently { writer(&rwm, num_iterations, &activity, cdone) }
    let mutable i: integer = 0
    {
        i = 0
        while i < num_readers / 2 {
            concurrently { reader(&rwm, num_iterations, &activity, cdone) }
            i += 1
        }
    }
    concurrently { writer(&rwm, num_iterations, &activity, cdone) }
    while i < num_readers {
        concurrently { reader(&rwm, num_iterations, &activity, cdone) }
        i += 1
    }
    {
        let mutable i = 0
        while i < 2 + num_readers {
            cdone.receive()
            i += 1
        }
    }
}

export function test_rw_mutex(mutable t: &testing::T) {
    let mutable m: RWMutex = sync_pkg::RWMutex {}
    m.lock()
    if m.try_lock() {
        t.fatalf("TryLock succeeded with mutex locked")
    }
    if m.try_r_lock() {
        t.fatalf("TryRLock succeeded with mutex locked")
    }
    m.unlock()
    if not m.try_lock() {
        t.fatalf("TryLock failed with mutex unlocked")
    }
    m.unlock()
    if not m.try_r_lock() {
        t.fatalf("TryRLock failed with mutex unlocked")
    }
    if not m.try_r_lock() {
        t.fatalf("TryRLock failed with mutex rlocked")
    }
    if m.try_lock() {
        t.fatalf("TryLock succeeded with mutex rlocked")
    }
    m.r_unlock()
    m.r_unlock()
    defer runtime::gomaxprocs(runtime::gomaxprocs(-1))
    let mutable n = 1000
    if testing::short() {
        n = 5
    }
    hammer_rw_mutex(1, 1, n)
    hammer_rw_mutex(1, 3, n)
    hammer_rw_mutex(1, 10, n)
    hammer_rw_mutex(4, 1, n)
    hammer_rw_mutex(4, 3, n)
    hammer_rw_mutex(4, 10, n)
    hammer_rw_mutex(10, 1, n)
    hammer_rw_mutex(10, 3, n)
    hammer_rw_mutex(10, 10, n)
    hammer_rw_mutex(10, 5, n)
}

export function test_r_locker(mutable t: &testing::T) {
    let mutable wl: RWMutex = sync_pkg::RWMutex {}
    let mutable rl: Locker = nil
    let wlocked = Channel<boolean>::new(1)
    let rlocked = Channel<boolean>::new(1)
    rl = wl.r_locker()
    let n = 10
    concurrently { function() {
        {
            let mutable i = 0
            while i < n {
                rl.lock()
                rl.lock()
                rlocked.send(true)
                wl.lock()
                wlocked.send(true)
                i += 1
            }
        }
    }() }
    {
        let mutable i = 0
        while i < n {
            rlocked.receive()
            rl.unlock()
            wait race {
                wlocked.receive() => {
                    t.fatal("RLocker() didn't read-lock it")
                }
                _ => {
                }
            }
            rl.unlock()
            wlocked.receive()
            wait race {
                rlocked.receive() => {
                    t.fatal("RLocker() didn't respect the write lock")
                }
                _ => {
                }
            }
            wl.unlock()
            i += 1
        }
    }
}

export function benchmark_rw_mutex_uncontended(mutable b: &testing::B) {
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable rwm = PaddedRWMutex_rwmutex_test_0 {}
        while pb.next() {
            rwm.rw_mutex.r_lock()
            rwm.rw_mutex.r_lock()
            rwm.rw_mutex.r_unlock()
            rwm.rw_mutex.r_unlock()
            rwm.rw_mutex.lock()
            rwm.rw_mutex.unlock()
        }
    })
}

function benchmark_rw_mutex(mutable b: &testing::B, local_work: integer, write_ratio: integer) {
    let mutable rwm: RWMutex = sync_pkg::RWMutex {}
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable foo = 0
        while pb.next() {
            foo += 1
            if foo % write_ratio == 0 {
                rwm.lock()
                rwm.unlock()
            } else {
                rwm.r_lock()
                {
                    let mutable i = 0
                    while i != local_work {
                        foo *= 2
                        foo /= 2
                        i += 1
                    }
                }
                rwm.r_unlock()
            }
        }
        _ = foo
    })
}

export function benchmark_rw_mutex_write100(b: &testing::B) {
    benchmark_rw_mutex(b, 0, 100)
}

export function benchmark_rw_mutex_write10(b: &testing::B) {
    benchmark_rw_mutex(b, 0, 10)
}

export function benchmark_rw_mutex_work_write100(b: &testing::B) {
    benchmark_rw_mutex(b, 100, 100)
}

export function benchmark_rw_mutex_work_write10(b: &testing::B) {
    benchmark_rw_mutex(b, 100, 10)
}

struct PaddedRWMutex_rwmutex_test_0 {
    export rw_mutex: RWMutex,
    pad: [uint32; 32],
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).lock() {
    self_recv.rw_mutex.lock()
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).r_lock() {
    self_recv.rw_mutex.r_lock()
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).r_locker() -> sync_pkg::Locker {
    return self_recv.rw_mutex.r_locker()
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).r_unlock() {
    self_recv.rw_mutex.r_unlock()
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).try_lock() -> boolean {
    return self_recv.rw_mutex.try_lock()
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).try_r_lock() -> boolean {
    return self_recv.rw_mutex.try_r_lock()
}

export function (self_recv: &PaddedRWMutex_rwmutex_test_0).unlock() {
    self_recv.rw_mutex.unlock()
}
