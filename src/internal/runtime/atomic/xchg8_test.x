// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/xchg8_test.go
module atomic_test

import internal.runtime.atomic
import testing
import unsafe as _

//go:linkname test_xchg8 internal/runtime/atomic.TestXchg8
export function test_xchg8(mutable t: &testing::T) {
    let mutable a: [uint8; 16] = ([byte; 16])::zero()
    for i in 0..<a.length() {
        let next = (i + 50) as uint8
        a[i] = next
    }
    let mutable b = a
    for i in 0..<a.length() {
        let next = (i + 100) as uint8
        let pa = atomic::xchg8(&a[i], next)
        let pb = b[i]
        b[i] = next
        if pa != pb {
            t.errorf("atomic.Xchg8(a[%d]); %d != %d", i, pa, pb)
        }
        if a != b {
            t.errorf("after atomic.Xchg8(a[%d]); %d != %d", i, a, b)
        }
        if t.failed() {
            break
        }
    }
}

//go:linkname benchmark_xchg8 internal/runtime/atomic.BenchmarkXchg8
export function benchmark_xchg8(b: &testing::B) {
    let mutable x: [uint8; 512] = ([byte; 512])::zero()
    sink = &x
    {
        let mutable i = 0
        while i < b.n {
            atomic::xchg8(&x[255], i as uint8)
            i += 1
        }
    }
}

//go:linkname benchmark_xchg8_parallel internal/runtime/atomic.BenchmarkXchg8Parallel
export function benchmark_xchg8_parallel(mutable b: &testing::B) {
    let mutable x: [uint8; 512] = ([byte; 512])::zero()
    sink = &x
    b.run_parallel(function(mutable pb: &testing::PB) {
        let mutable i = 0 as uint8
        while pb.next() {
            atomic::xchg8(&x[255], i)
            i += 1
        }
    })
}
