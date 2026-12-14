// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/bench_test.go
module atomic_test

import internal.runtime.atomic
import testing
import unsafe as _

let mutable sink: any

//go:linkname benchmark_atomic_load64 internal/runtime/atomic.BenchmarkAtomicLoad64
export function benchmark_atomic_load64(b: &testing::B) {
    let mutable x: uint64 = 0
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            _ = atomic::load64(&x)
            i += 1
        }
    }
}

//go:linkname benchmark_atomic_store64 internal/runtime/atomic.BenchmarkAtomicStore64
export function benchmark_atomic_store64(b: &testing::B) {
    let mutable x: uint64 = 0
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::store64(&x, 0)
            i += 1
        }
    }
}

//go:linkname benchmark_atomic_load internal/runtime/atomic.BenchmarkAtomicLoad
export function benchmark_atomic_load(b: &testing::B) {
    let mutable x: uint32 = 0
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            _ = atomic::load(&x)
            i += 1
        }
    }
}

//go:linkname benchmark_atomic_store internal/runtime/atomic.BenchmarkAtomicStore
export function benchmark_atomic_store(b: &testing::B) {
    let mutable x: uint32 = 0
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::store(&x, 0)
            i += 1
        }
    }
}

//go:linkname benchmark_atomic_load8 internal/runtime/atomic.BenchmarkAtomicLoad8
export function benchmark_atomic_load8(b: &testing::B) {
    let mutable x: uint8 = 0
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::load8(&x)
            i += 1
        }
    }
}

//go:linkname benchmark_atomic_store8 internal/runtime/atomic.BenchmarkAtomicStore8
export function benchmark_atomic_store8(b: &testing::B) {
    let mutable x: uint8 = 0
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::store8(&x, 0)
            i += 1
        }
    }
}

//go:linkname benchmark_and8 internal/runtime/atomic.BenchmarkAnd8
export function benchmark_and8(b: &testing::B) {
    let mutable x: [uint8; 512] = ([byte; 512])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::and8(&x[255], i as uint8)
            i += 1
        }
    }
}

//go:linkname benchmark_and internal/runtime/atomic.BenchmarkAnd
export function benchmark_and(b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::and_also(&x[63], i as uint32)
            i += 1
        }
    }
}

//go:linkname benchmark_and8_parallel internal/runtime/atomic.BenchmarkAnd8Parallel
export function benchmark_and8_parallel(mutable b: &testing::B) {
    let mutable x: [uint8; 512] = ([byte; 512])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint8
        while pb.next() {
            atomic::and8(&x[255], i)
            i += 1
        }
    })
}

//go:linkname benchmark_and_parallel internal/runtime/atomic.BenchmarkAndParallel
export function benchmark_and_parallel(mutable b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint32
        while pb.next() {
            atomic::and_also(&x[63], i)
            i += 1
        }
    })
}

//go:linkname benchmark_or8 internal/runtime/atomic.BenchmarkOr8
export function benchmark_or8(b: &testing::B) {
    let mutable x: [uint8; 512] = ([byte; 512])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::or8(&x[255], i as uint8)
            i += 1
        }
    }
}

//go:linkname benchmark_or internal/runtime/atomic.BenchmarkOr
export function benchmark_or(b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::or_else(&x[63], i as uint32)
            i += 1
        }
    }
}

//go:linkname benchmark_or8_parallel internal/runtime/atomic.BenchmarkOr8Parallel
export function benchmark_or8_parallel(mutable b: &testing::B) {
    let mutable x: [uint8; 512] = ([byte; 512])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint8
        while pb.next() {
            atomic::or8(&x[255], i)
            i += 1
        }
    })
}

//go:linkname benchmark_or_parallel internal/runtime/atomic.BenchmarkOrParallel
export function benchmark_or_parallel(mutable b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint32
        while pb.next() {
            atomic::or_else(&x[63], i)
            i += 1
        }
    })
}

//go:linkname benchmark_xadd internal/runtime/atomic.BenchmarkXadd
export function benchmark_xadd(mutable b: &testing::B) {
    let mutable x: uint32 = 0
    let ptr = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            atomic::xadd(ptr, 1)
        }
    })
}

//go:linkname benchmark_xadd64 internal/runtime/atomic.BenchmarkXadd64
export function benchmark_xadd64(mutable b: &testing::B) {
    let mutable x: uint64 = 0
    let ptr = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            atomic::xadd64(ptr, 1)
        }
    })
}

//go:linkname benchmark_cas internal/runtime/atomic.BenchmarkCas
export function benchmark_cas(mutable b: &testing::B) {
    let mutable x: uint32 = 0
    x = 1
    let ptr = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            atomic::cas(ptr, 1, 0)
            atomic::cas(ptr, 0, 1)
        }
    })
}

//go:linkname benchmark_cas64 internal/runtime/atomic.BenchmarkCas64
export function benchmark_cas64(mutable b: &testing::B) {
    let mutable x: uint64 = 0
    x = 1
    let ptr = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        while pb.next() {
            atomic::cas64(ptr, 1, 0)
            atomic::cas64(ptr, 0, 1)
        }
    })
}

//go:linkname benchmark_xchg internal/runtime/atomic.BenchmarkXchg
export function benchmark_xchg(mutable b: &testing::B) {
    let mutable x: uint32 = 0
    x = 1
    let ptr = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable y: uint32 = 0
        y = 1
        while pb.next() {
            y = atomic::xchg(ptr, y)
            y += 1
        }
    })
}

//go:linkname benchmark_xchg64 internal/runtime/atomic.BenchmarkXchg64
export function benchmark_xchg64(mutable b: &testing::B) {
    let mutable x: uint64 = 0
    x = 1
    let ptr = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable y: uint64 = 0
        y = 1
        while pb.next() {
            y = atomic::xchg64(ptr, y)
            y += 1
        }
    })
}
