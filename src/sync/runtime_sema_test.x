// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/runtime_sema_test.go
module sync_test

import runtime
import sync as .
import testing
import unsafe as _

//go:linkname benchmark_sema_uncontended sync.BenchmarkSemaUncontended
export function benchmark_sema_uncontended(mutable b: &testing::B) {
    struct PaddedSem {
        sem: uint32,
        pad: [uint32; 32],
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable sem = &PaddedSem {}
        while pb.next() {
            runtime_semrelease(&sem.sem, false, 0)
            runtime_semacquire(&sem.sem)
        }
    })
}

//go:linkname benchmark_sema sync.benchmarkSema
function benchmark_sema(mutable b: &testing::B, block: boolean, work: boolean) {
    if b.n == 0 {
        return
    }
    let mutable sem = 0 as uint32
    if block {
        let done = Channel<boolean>::new()
        concurrently { function() {
            {
                let mutable p = 0
                while p < runtime::gomaxprocs(0) / 2 {
                    runtime_semacquire(&sem)
                    p += 1
                }
            }
            done.send(true)
        }() }
        defer function() {
            done.receive()
        }()
    }
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable foo = 0
        while pb.next() {
            runtime_semrelease(&sem, false, 0)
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
            runtime_semacquire(&sem)
        }
        _ = foo
        runtime_semrelease(&sem, false, 0)
    })
}

//go:linkname benchmark_sema_synt_nonblock sync.BenchmarkSemaSyntNonblock
export function benchmark_sema_synt_nonblock(b: &testing::B) {
    benchmark_sema(b, false, false)
}

//go:linkname benchmark_sema_synt_block sync.BenchmarkSemaSyntBlock
export function benchmark_sema_synt_block(b: &testing::B) {
    benchmark_sema(b, true, false)
}

//go:linkname benchmark_sema_work_nonblock sync.BenchmarkSemaWorkNonblock
export function benchmark_sema_work_nonblock(b: &testing::B) {
    benchmark_sema(b, false, true)
}

//go:linkname benchmark_sema_work_block sync.BenchmarkSemaWorkBlock
export function benchmark_sema_work_block(b: &testing::B) {
    benchmark_sema(b, true, true)
}
