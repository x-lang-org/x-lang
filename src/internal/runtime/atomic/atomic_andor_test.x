// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// TODO(61395): move these tests to atomic_test.go once And/Or have
// implementations for all architectures.

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_andor_test.go
module atomic_test

import internal.runtime.atomic
import testing
import unsafe as _

//go:linkname test_and32 internal/runtime/atomic.TestAnd32
export function test_and32(mutable t: &testing::T) {
    let mutable x = 0xffffffff as uint32
    {
        let mutable i = 0 as uint32
        while i < 32 {
            let old = x
            let v = atomic::and32(&x, ~(1 << i))
            {
                let r = (0xffffffff as uint32) << (i + 1)
                if x != r or v != old {
                    t.fatalf("clearing bit %#x: want %#x, got new %#x and old %#v", (1 << i) as uint32, r, x, v)
                }
            }
            i += 1
        }
    }
    let mutable a = ([uint32])::with_length(1 << 12)
    for i in 0..<a.length() {
        a[i] = 0xffffffff
    }
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 32 {
            let m = ~((1 << i) as uint32)
            concurrently { function() {
                for i in 0..<a.length() {
                    atomic::and_also(&a[i], m)
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 32 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0 {
            t.fatalf("a[%v] not cleared: want %#x, got %#x", i, 0 as uint32, v)
        }
    }
}

//go:linkname test_and64 internal/runtime/atomic.TestAnd64
export function test_and64(mutable t: &testing::T) {
    let mutable x = 0xffffffffffffffff as uint64
    sink = &x
    {
        let mutable i = 0 as uint64
        while i < 64 {
            let old = x
            let v = atomic::and64(&x, ~(1 << i))
            {
                let r = (0xffffffffffffffff as uint64) << (i + 1)
                if x != r or v != old {
                    t.fatalf("clearing bit %#x: want %#x, got new %#x and old %#v", (1 << i) as uint64, r, x, v)
                }
            }
            i += 1
        }
    }
    let mutable a = ([uint64])::with_length(1 << 12)
    for i in 0..<a.length() {
        a[i] = 0xffffffffffffffff
    }
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 64 {
            let m = ~((1 << i) as uint64)
            concurrently { function() {
                for i in 0..<a.length() {
                    atomic::and64(&a[i], m)
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 64 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0 {
            t.fatalf("a[%v] not cleared: want %#x, got %#x", i, 0 as uint64, v)
        }
    }
}

//go:linkname test_or32 internal/runtime/atomic.TestOr32
export function test_or32(mutable t: &testing::T) {
    let mutable x = 0 as uint32
    {
        let mutable i = 0 as uint32
        while i < 32 {
            let old = x
            let v = atomic::or32(&x, 1 << i)
            {
                let r = ((1 as uint32) << (i + 1)) - 1
                if x != r or v != old {
                    t.fatalf("setting bit %#x: want %#x, got new %#x and old %#v", (1 << i) as uint32, r, x, v)
                }
            }
            i += 1
        }
    }
    let mutable a = ([uint32])::with_length(1 << 12)
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 32 {
            let m = (1 << i) as uint32
            concurrently { function() {
                for i in 0..<a.length() {
                    atomic::or32(&a[i], m)
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 32 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0xffffffff {
            t.fatalf("a[%v] not fully set: want %#x, got %#x", i, 0xffffffff as uint32, v)
        }
    }
}

//go:linkname test_or64 internal/runtime/atomic.TestOr64
export function test_or64(mutable t: &testing::T) {
    let mutable x = 0 as uint64
    sink = &x
    {
        let mutable i = 0 as uint64
        while i < 64 {
            let old = x
            let v = atomic::or64(&x, 1 << i)
            {
                let r = ((1 as uint64) << (i + 1)) - 1
                if x != r or v != old {
                    t.fatalf("setting bit %#x: want %#x, got new %#x and old %#v", (1 << i) as uint64, r, x, v)
                }
            }
            i += 1
        }
    }
    let mutable a = ([uint64])::with_length(1 << 12)
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 64 {
            let m = (1 << i) as uint64
            concurrently { function() {
                for i in 0..<a.length() {
                    atomic::or64(&a[i], m)
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 64 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0xffffffffffffffff {
            t.fatalf("a[%v] not fully set: want %#x, got %#x", i, 0xffffffffffffffff as uint64, v)
        }
    }
}

//go:linkname benchmark_and32 internal/runtime/atomic.BenchmarkAnd32
export function benchmark_and32(b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::and32(&x[63], i as uint32)
            i += 1
        }
    }
}

//go:linkname benchmark_and32_parallel internal/runtime/atomic.BenchmarkAnd32Parallel
export function benchmark_and32_parallel(mutable b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint32
        while pb.next() {
            atomic::and32(&x[63], i)
            i += 1
        }
    })
}

//go:linkname benchmark_and64 internal/runtime/atomic.BenchmarkAnd64
export function benchmark_and64(b: &testing::B) {
    let mutable x: [uint64; 128] = ([uint64; 128])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::and64(&x[63], i as uint64)
            i += 1
        }
    }
}

//go:linkname benchmark_and64_parallel internal/runtime/atomic.BenchmarkAnd64Parallel
export function benchmark_and64_parallel(mutable b: &testing::B) {
    let mutable x: [uint64; 128] = ([uint64; 128])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint64
        while pb.next() {
            atomic::and64(&x[63], i)
            i += 1
        }
    })
}

//go:linkname benchmark_or32 internal/runtime/atomic.BenchmarkOr32
export function benchmark_or32(b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::or32(&x[63], i as uint32)
            i += 1
        }
    }
}

//go:linkname benchmark_or32_parallel internal/runtime/atomic.BenchmarkOr32Parallel
export function benchmark_or32_parallel(mutable b: &testing::B) {
    let mutable x: [uint32; 128] = ([uint32; 128])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint32
        while pb.next() {
            atomic::or32(&x[63], i)
            i += 1
        }
    })
}

//go:linkname benchmark_or64 internal/runtime/atomic.BenchmarkOr64
export function benchmark_or64(b: &testing::B) {
    let mutable x: [uint64; 128] = ([uint64; 128])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::or64(&x[63], i as uint64)
            i += 1
        }
    }
}

//go:linkname benchmark_or64_parallel internal/runtime/atomic.BenchmarkOr64Parallel
export function benchmark_or64_parallel(mutable b: &testing::B) {
    let mutable x: [uint64; 128] = ([uint64; 128])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint64
        while pb.next() {
            atomic::or64(&x[63], i)
            i += 1
        }
    })
}
