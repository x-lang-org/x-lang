// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// GOMAXPROCS=10 go test

// Translated from go1.27.5 src/sync/mutex_test.go
module sync_test

import fmt
import internal.testenv
import os
import os.exec
import runtime
import strings
import sync as .
import testing
import time
import unsafe as _

//go:linkname hammer_semaphore sync.HammerSemaphore
export function hammer_semaphore(s: &uint32, loops: integer, cdone: Channel<boolean>) {
    {
        let mutable i = 0
        while i < loops {
            runtime_semacquire(s)
            runtime_semrelease(s, false, 0)
            i += 1
        }
    }
    cdone.send(true)
}

//go:linkname test_semaphore sync.TestSemaphore
export function test_semaphore(t: &testing::T) {
    let mutable s = &uint32::zero()
    *s = 1
    let c = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 10 {
            concurrently { hammer_semaphore(s, 1000, c) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            c.receive()
            i += 1
        }
    }
}

//go:linkname benchmark_uncontended_semaphore sync.BenchmarkUncontendedSemaphore
export function benchmark_uncontended_semaphore(b: &testing::B) {
    let mutable s = &uint32::zero()
    *s = 1
    hammer_semaphore(s, b.n, Channel<boolean>::new(2))
}

//go:linkname benchmark_contended_semaphore sync.BenchmarkContendedSemaphore
export function benchmark_contended_semaphore(mutable b: &testing::B) {
    b.stop_timer()
    let mutable s = &uint32::zero()
    *s = 1
    let c = Channel<boolean>::new()
    defer runtime::gomaxprocs(runtime::gomaxprocs(2))
    b.start_timer()
    concurrently { hammer_semaphore(s, b.n / 2, c) }
    concurrently { hammer_semaphore(s, b.n / 2, c) }
    c.receive()
    c.receive()
}

//go:linkname hammer_mutex sync.HammerMutex
export function hammer_mutex(mutable m: &Mutex, loops: integer, cdone: Channel<boolean>) {
    {
        let mutable i = 0
        while i < loops {
            if i % 3 == 0 {
                if m.try_lock() {
                    m.unlock()
                }
                i += 1
                continue
            }
            m.lock()
            m.unlock()
            i += 1
        }
    }
    cdone.send(true)
}

//go:linkname test_mutex sync.TestMutex
export function test_mutex(mutable t: &testing::T) {
    {
        let n = runtime::set_mutex_profile_fraction(1)
        if n != 0 {
            t.logf("got mutexrate %d expected 0", n)
        }
    }
    defer runtime::set_mutex_profile_fraction(0)
    let mutable m = &Mutex {}
    m.lock()
    if m.try_lock() {
        t.fatalf("TryLock succeeded with mutex locked")
    }
    m.unlock()
    if not m.try_lock() {
        t.fatalf("TryLock failed with mutex unlocked")
    }
    m.unlock()
    let c = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 10 {
            concurrently { hammer_mutex(m, 1000, c) }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 10 {
            c.receive()
            i += 1
        }
    }
}

//go:linkname misuse_tests sync.misuseTests
let misuse_tests: [struct { name: string, f: () -> unit }] = [struct { name: string, f: () -> unit } { name: "Mutex.Unlock", f: function() {
    let mutable mu: Mutex = sync::Mutex {}
    mu.unlock()
} }, struct { name: string, f: () -> unit } { name: "Mutex.Unlock2", f: function() {
    let mutable mu: Mutex = sync::Mutex {}
    mu.lock()
    mu.unlock()
    mu.unlock()
} }, struct { name: string, f: () -> unit } { name: "RWMutex.Unlock", f: function() {
    let mutable mu: RWMutex = sync::RWMutex {}
    mu.unlock()
} }, struct { name: string, f: () -> unit } { name: "RWMutex.Unlock2", f: function() {
    let mutable mu: RWMutex = sync::RWMutex {}
    mu.r_lock()
    mu.unlock()
} }, struct { name: string, f: () -> unit } { name: "RWMutex.Unlock3", f: function() {
    let mutable mu: RWMutex = sync::RWMutex {}
    mu.lock()
    mu.unlock()
    mu.unlock()
} }, struct { name: string, f: () -> unit } { name: "RWMutex.RUnlock", f: function() {
    let mutable mu: RWMutex = sync::RWMutex {}
    mu.r_unlock()
} }, struct { name: string, f: () -> unit } { name: "RWMutex.RUnlock2", f: function() {
    let mutable mu: RWMutex = sync::RWMutex {}
    mu.lock()
    mu.r_unlock()
} }, struct { name: string, f: () -> unit } { name: "RWMutex.RUnlock3", f: function() {
    let mutable mu: RWMutex = sync::RWMutex {}
    mu.r_lock()
    mu.r_unlock()
    mu.r_unlock()
} }]

function init() {
    if os::args.length() == 3 and os::args[1] == "TESTMISUSE" {
        for test in misuse_tests {
            if test.name == os::args[2] {
                function() {
                    defer function() {
                        recover()
                    }()
                    test.f()
                }()
                fmt::printf("test completed\n")
                os::exit(0)
            }
        }
        fmt::printf("unknown test\n")
        os::exit(0)
    }
}

//go:linkname test_mutex_misuse sync.TestMutexMisuse
export function test_mutex_misuse(mutable t: &testing::T) {
    for test in misuse_tests {
        let (out, err) = exec::command(testenv::executable(t), "TESTMISUSE", test.name).combined_output()
        if err == nil or not strings::contains(out as string, "unlocked") {
            t.errorf("%s: did not find failure with message about unlocked lock: %s\n%s\n", test.name, err, out)
        }
    }
}

//go:linkname test_mutex_fairness sync.TestMutexFairness
export function test_mutex_fairness(mutable t: &testing::T) {
    let mutable mu: Mutex = sync::Mutex {}
    let stop = Channel<boolean>::new()
    defer stop.close()
    concurrently { function() {
        loop {
            mu.lock()
            time::sleep(100 * time::MICROSECOND)
            mu.unlock()
            wait race {
                stop.receive() => {
                    return
                }
                _ => {
                }
            }
        }
    }() }
    let done = Channel<boolean>::new(1)
    concurrently { function() {
        {
            let mutable i = 0
            while i < 10 {
                time::sleep(100 * time::MICROSECOND)
                mu.lock()
                mu.unlock()
                i += 1
            }
        }
        done.send(true)
    }() }
    wait race {
        done.receive() => {
        }
        time::after(10 * time::SECOND).receive() => {
            t.fatalf("can't acquire Mutex in 10 seconds")
        }
    }
}

//go:linkname benchmark_mutex_uncontended sync.BenchmarkMutexUncontended
export function benchmark_mutex_uncontended(mutable b: &testing::B) {
    struct PaddedMutex {
        export mutex: Mutex,
        pad: [uint8; 128],
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable mu = PaddedMutex {}
        while pb.next() {
            mu.mutex.lock()
            mu.mutex.unlock()
        }
    })
}

//go:linkname benchmark_mutex_inner sync.benchmarkMutex
function benchmark_mutex_inner(mutable b: &testing::B, slack: boolean, work: boolean) {
    let mutable mu: Mutex = sync::Mutex {}
    if slack {
        b.set_parallelism(10)
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable foo = 0
        while pb.next() {
            mu.lock()
            mu.unlock()
            if work {
                {
                    let mutable i = 0
                    while i < 100 {
                        foo *= 2
                        foo /= 2
                        i += 1
                    }
                }
            }
        }
        _ = foo
    })
}

//go:linkname benchmark_mutex sync.BenchmarkMutex
export function benchmark_mutex(b: &testing::B) {
    benchmark_mutex_inner(b, false, false)
}

//go:linkname benchmark_mutex_slack sync.BenchmarkMutexSlack
export function benchmark_mutex_slack(b: &testing::B) {
    benchmark_mutex_inner(b, true, false)
}

//go:linkname benchmark_mutex_work sync.BenchmarkMutexWork
export function benchmark_mutex_work(b: &testing::B) {
    benchmark_mutex_inner(b, false, true)
}

//go:linkname benchmark_mutex_work_slack sync.BenchmarkMutexWorkSlack
export function benchmark_mutex_work_slack(b: &testing::B) {
    benchmark_mutex_inner(b, true, true)
}

//go:linkname benchmark_mutex_no_spin sync.BenchmarkMutexNoSpin
export function benchmark_mutex_no_spin(mutable b: &testing::B) {
    let mutable m: Mutex = sync::Mutex {}
    let mutable acc0: uint64 = 0
    let mutable acc1: uint64 = 0
    b.set_parallelism(4)
    b.run_parallel(function(mutable pb: &testing::PB) {
        let c = Channel<boolean>::new()
        let mutable data: [uint64; 4 << 10] = ([uint64; 4096])::zero()
        {
            let mutable i = 0
            while pb.next() {
                if i % 4 == 0 {
                    m.lock()
                    acc0 -= 100
                    acc1 += 100
                    m.unlock()
                } else {
                    {
                        let mutable i = 0
                        while i < data.length() {
                            data[i] += 1
                            i += 4
                        }
                    }
                    concurrently { function() {
                        c.send(true)
                    }() }
                    c.receive()
                }
                i += 1
            }
        }
    })
}

//go:linkname benchmark_mutex_spin sync.BenchmarkMutexSpin
export function benchmark_mutex_spin(mutable b: &testing::B) {
    let mutable m: Mutex = sync::Mutex {}
    let mutable acc0: uint64 = 0
    let mutable acc1: uint64 = 0
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable data: [uint64; 16 << 10] = ([uint64; 16384])::zero()
        {
            let mutable i = 0
            while pb.next() {
                m.lock()
                acc0 -= 100
                acc1 += 100
                m.unlock()
                {
                    let mutable i = 0
                    while i < data.length() {
                        data[i] += 1
                        i += 4
                    }
                }
                i += 1
            }
        }
    })
}
