// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// GOMAXPROCS=10 go test
// This is a copy of sync/rwmutex_test.go rewritten to test the
// runtime rwmutex.

// Translated from go1.27.5 src/runtime/rwmutex_test.go
module runtime_test

import fmt
import runtime as .
import runtime.debug
import sync.atomic
import testing
import unsafe as _

//go:linkname parallel_reader runtime.parallelReader
function parallel_reader(m: &RWMutex, clocked: Channel<boolean>, mutable cunlock: &atomic::Bool, cdone: Channel<boolean>) {
    m.r_lock()
    clocked.send(true)
    while not cunlock.load() {
    }
    m.r_unlock()
    cdone.send(true)
}

//go:linkname do_test_parallel_readers runtime.doTestParallelReaders
function do_test_parallel_readers(num_readers: integer) {
    gomaxprocs(num_readers + 1)
    let mutable m: RWMutex = any::zero()
    m.init()
    let clocked = Channel<boolean>::new(num_readers)
    let mutable cunlock = atomic::Bool {}
    let cdone = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < num_readers {
            concurrently { parallel_reader(&m, clocked, &cunlock, cdone) }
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
    cunlock.store(true)
    {
        let mutable i = 0
        while i < num_readers {
            cdone.receive()
            i += 1
        }
    }
}

//go:linkname test_parallel_rw_mutex_readers runtime.TestParallelRWMutexReaders
export function test_parallel_rw_mutex_readers(mutable t: &testing::T) {
    if GOARCH == "wasm" {
        t.skip("wasm has no threads yet")
    }
    defer gomaxprocs(gomaxprocs(-1))
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    gc()
    do_test_parallel_readers(1)
    do_test_parallel_readers(3)
    do_test_parallel_readers(4)
}

function reader(rwm: &RWMutex, num_iterations: integer, activity: &int32, cdone: Channel<boolean>) {
    {
        let mutable i = 0
        while i < num_iterations {
            rwm.r_lock()
            let n = atomic::add_int32(activity, 1)
            if n < 1 or n >= 10000 {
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

function writer(rwm: &RWMutex, num_iterations: integer, activity: &int32, cdone: Channel<boolean>) {
    {
        let mutable i = 0
        while i < num_iterations {
            rwm.lock()
            let n = atomic::add_int32(activity, 10000)
            if n != 10000 {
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

//go:linkname hammer_rw_mutex runtime.HammerRWMutex
export function hammer_rw_mutex(gomaxprocs: integer, num_readers: integer, num_iterations: integer) {
    gomaxprocs(gomaxprocs)
    let mutable activity: int32 = 0
    let mutable rwm: RWMutex = any::zero()
    rwm.init()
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

//go:linkname test_rw_mutex runtime.TestRWMutex
export function test_rw_mutex(t: &testing::T) {
    defer gomaxprocs(gomaxprocs(-1))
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

//go:linkname benchmark_rw_mutex_uncontended runtime.BenchmarkRWMutexUncontended
export function benchmark_rw_mutex_uncontended(mutable b: &testing::B) {
    struct PaddedRWMutex {
        export rw_mutex: RWMutex,
        pad: [uint32; 32],
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let rwm = PaddedRWMutex {}
        rwm.init()
        while pb.next() {
            rwm.r_lock()
            rwm.r_lock()
            rwm.r_unlock()
            rwm.r_unlock()
            rwm.lock()
            rwm.unlock()
        }
    })
}

//go:linkname benchmark_rw_mutex runtime.benchmarkRWMutex
function benchmark_rw_mutex(mutable b: &testing::B, local_work: integer, write_ratio: integer) {
    let rwm: RWMutex = any::zero()
    rwm.init()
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

//go:linkname benchmark_rw_mutex_write100 runtime.BenchmarkRWMutexWrite100
export function benchmark_rw_mutex_write100(b: &testing::B) {
    benchmark_rw_mutex(b, 0, 100)
}

//go:linkname benchmark_rw_mutex_write10 runtime.BenchmarkRWMutexWrite10
export function benchmark_rw_mutex_write10(b: &testing::B) {
    benchmark_rw_mutex(b, 0, 10)
}

//go:linkname benchmark_rw_mutex_work_write100 runtime.BenchmarkRWMutexWorkWrite100
export function benchmark_rw_mutex_work_write100(b: &testing::B) {
    benchmark_rw_mutex(b, 100, 100)
}

//go:linkname benchmark_rw_mutex_work_write10 runtime.BenchmarkRWMutexWorkWrite10
export function benchmark_rw_mutex_work_write10(b: &testing::B) {
    benchmark_rw_mutex(b, 100, 10)
}
