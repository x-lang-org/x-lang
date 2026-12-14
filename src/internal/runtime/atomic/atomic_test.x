// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/atomic/atomic_test.go
module atomic_test

import internal.goarch
import internal.runtime.atomic
import runtime
import testing
import unsafe

//go:linkname run_parallel internal/runtime/atomic.runParallel
function run_parallel(n: integer, iter: integer, f: () -> unit) {
    defer runtime::gomaxprocs(runtime::gomaxprocs(n as integer))
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < n {
            concurrently { function() {
                {
                    let mutable j = 0
                    while j < iter {
                        f()
                        j += 1
                    }
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < n {
            done.receive()
            i += 1
        }
    }
}

//go:linkname test_xadduintptr internal/runtime/atomic.TestXadduintptr
export function test_xadduintptr(mutable t: &testing::T) {
    let mutable n = 20
    let mutable iter = 100000
    if testing::short() {
        n = 10
        iter = 10000
    }
    let inc = 100 as uintptr
    let mutable total = 0 as uintptr
    run_parallel(n, iter, function() {
        atomic::xadduintptr(&total, inc)
    })
    {
        let want = ((n * iter) as uintptr) * inc
        if want != total {
            t.fatalf("xadduintpr error, want %d, got %d", want, total)
        }
    }
    total = 0
    run_parallel(n, iter, function() {
        atomic::xadduintptr(&total, inc)
        atomic::xadduintptr(&total, (-(inc as int64)) as uintptr)
    })
    if total != 0 {
        t.fatalf("xadduintpr total error, want %d, got %d", 0, total)
    }
}

//go:linkname test_xadduintptr_on_uint64 internal/runtime/atomic.TestXadduintptrOnUint64
// Tests that xadduintptr correctly updates 64-bit values. The place where
// we actually do so is mstats.go, functions mSysStat{Inc,Dec}.
export function test_xadduintptr_on_uint64(mutable t: &testing::T) {
    if goarch::BIG_ENDIAN {
        t.skip("skip xadduintptr on big endian architecture")
    }
    const INC = 100
    let mutable val = 0 as uint64
    atomic::xadduintptr((&val) as unsafe::Pointer as &uintptr, INC)
    if INC != val {
        t.fatalf("xadduintptr should increase lower-order bits, want %d, got %d", INC, val)
    }
}

//go:linkname should_panic internal/runtime/atomic.shouldPanic
function should_panic(mutable t: &testing::T, name: string, f: () -> unit) {
    defer function() {
        runtime::gc()
        let err = recover()
        let want = "unaligned 64-bit atomic operation"
        if err == nil {
            t.errorf("%s did not panic", name)
        } else {
            {
                let (s, _) = try_as<string>(err)
                if s != want {
                    t.errorf("%s: wanted panic %q, got %q", name, want, err)
                }
            }
        }
    }()
    f()
}

//go:linkname test_unaligned64 internal/runtime/atomic.TestUnaligned64
// Variant of sync/atomic's TestUnaligned64:
export function test_unaligned64(mutable t: &testing::T) {
    if unsafe::sizeof(0 as integer) != 4 {
        t.skip("test only runs on 32-bit systems")
    }
    let mutable x = ([uint32])::with_length(4)
    let u = (((&x[0]) as unsafe::Pointer as uintptr) | 4) as unsafe::Pointer
    let up64 = u as &uint64
    let p64 = u as &int64
    should_panic(t, "Load64", function() {
        atomic::load64(up64)
    })
    should_panic(t, "Loadint64", function() {
        atomic::loadint64(p64)
    })
    should_panic(t, "Store64", function() {
        atomic::store64(up64, 0)
    })
    should_panic(t, "Xadd64", function() {
        atomic::xadd64(up64, 1)
    })
    should_panic(t, "Xchg64", function() {
        atomic::xchg64(up64, 1)
    })
    should_panic(t, "Cas64", function() {
        atomic::cas64(up64, 1, 2)
    })
}

//go:linkname test_and8 internal/runtime/atomic.TestAnd8
export function test_and8(mutable t: &testing::T) {
    let mutable x = 0xff as uint8
    {
        let mutable i = 0 as uint8
        while i < 8 {
            atomic::and8(&x, ~(1 << i))
            {
                let r = (0xff as uint8) << (i + 1)
                if x != r {
                    t.fatalf("clearing bit %#x: want %#x, got %#x", (1 << i) as uint8, r, x)
                }
            }
            i += 1
        }
    }
    let mutable a = ([uint8])::with_length(1 << 12)
    for i in 0..<a.length() {
        a[i] = 0xff
    }
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 8 {
            let m = ~((1 << i) as uint8)
            concurrently { function() {
                for i in 0..<a.length() {
                    atomic::and8(&a[i], m)
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0 {
            t.fatalf("a[%v] not cleared: want %#x, got %#x", i, 0 as uint8, v)
        }
    }
}

//go:linkname test_and internal/runtime/atomic.TestAnd
export function test_and(mutable t: &testing::T) {
    let mutable x = 0xffffffff as uint32
    {
        let mutable i = 0 as uint32
        while i < 32 {
            atomic::and_also(&x, ~(1 << i))
            {
                let r = (0xffffffff as uint32) << (i + 1)
                if x != r {
                    t.fatalf("clearing bit %#x: want %#x, got %#x", (1 << i) as uint32, r, x)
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

//go:linkname test_or8 internal/runtime/atomic.TestOr8
export function test_or8(mutable t: &testing::T) {
    let mutable x = 0 as uint8
    {
        let mutable i = 0 as uint8
        while i < 8 {
            atomic::or8(&x, 1 << i)
            {
                let r = ((1 as uint8) << (i + 1)) - 1
                if x != r {
                    t.fatalf("setting bit %#x: want %#x, got %#x", (1 as uint8) << i, r, x)
                }
            }
            i += 1
        }
    }
    let mutable a = ([uint8])::with_length(1 << 12)
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 8 {
            let m = (1 << i) as uint8
            concurrently { function() {
                for i in 0..<a.length() {
                    atomic::or8(&a[i], m)
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0xff {
            t.fatalf("a[%v] not fully set: want %#x, got %#x", i, 0xff as uint8, v)
        }
    }
}

//go:linkname test_or internal/runtime/atomic.TestOr
export function test_or(mutable t: &testing::T) {
    let mutable x = 0 as uint32
    {
        let mutable i = 0 as uint32
        while i < 32 {
            atomic::or_else(&x, 1 << i)
            {
                let r = ((1 as uint32) << (i + 1)) - 1
                if x != r {
                    t.fatalf("setting bit %#x: want %#x, got %#x", (1 as uint32) << i, r, x)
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
                    atomic::or_else(&a[i], m)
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

//go:linkname test_bitwise_contended8 internal/runtime/atomic.TestBitwiseContended8
export function test_bitwise_contended8(mutable t: &testing::T) {
    let mutable a = ([uint8])::with_length(16)
    let mutable n_1 = 1 << 16
    if testing::short() {
        n_1 = 1 << 10
    }
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 8 {
            let m = (1 << i) as uint8
            concurrently { function() {
                {
                    let mutable n = 0
                    while n < n_1 {
                        for i in 0..<a.length() {
                            atomic::or8(&a[i], m)
                            if atomic::load8(&a[i]) & m != m {
                                t.errorf("a[%v] bit %#x not set", i, m)
                            }
                            atomic::and8(&a[i], ~m)
                            if atomic::load8(&a[i]) & m != 0 {
                                t.errorf("a[%v] bit %#x not clear", i, m)
                            }
                        }
                        n += 1
                    }
                }
                done.send(true)
            }() }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            done.receive()
            i += 1
        }
    }
    for (i, v) in a {
        if v != 0 {
            t.fatalf("a[%v] not cleared: want %#x, got %#x", i, 0 as uint8, v)
        }
    }
}

//go:linkname test_bitwise_contended internal/runtime/atomic.TestBitwiseContended
export function test_bitwise_contended(mutable t: &testing::T) {
    let mutable a = ([uint32])::with_length(16)
    let mutable n_1 = 1 << 16
    if testing::short() {
        n_1 = 1 << 10
    }
    let done = Channel<boolean>::new()
    {
        let mutable i = 0
        while i < 32 {
            let m = (1 << i) as uint32
            concurrently { function() {
                {
                    let mutable n = 0
                    while n < n_1 {
                        for i in 0..<a.length() {
                            atomic::or_else(&a[i], m)
                            if atomic::load(&a[i]) & m != m {
                                t.errorf("a[%v] bit %#x not set", i, m)
                            }
                            atomic::and_also(&a[i], ~m)
                            if atomic::load(&a[i]) & m != 0 {
                                t.errorf("a[%v] bit %#x not clear", i, m)
                            }
                        }
                        n += 1
                    }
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

//go:linkname test_cas_rel internal/runtime/atomic.TestCasRel
export function test_cas_rel(mutable t: &testing::T) {
    const MAGIC = 0x5a5aa5a5
    let mutable x = struct { before: uint32, i: uint32, after: uint32, o: uint32, n: uint32 } {}
    x.before = MAGIC
    x.after = MAGIC
    {
        let mutable j = 0
        while j < 32 {
            x.i = (1 << j) + 0
            x.o = (1 << j) + 0
            x.n = (1 << j) + 1
            if not atomic::cas_rel(&x.i, x.o, x.n) {
                t.fatalf("should have swapped %#x %#x", x.o, x.n)
            }
            if x.i != x.n {
                t.fatalf("wrong x.i after swap: x.i=%#x x.n=%#x", x.i, x.n)
            }
            if x.before != MAGIC or x.after != MAGIC {
                t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC, MAGIC)
            }
            j += 1
        }
    }
}

//go:linkname test_storep_no_wb internal/runtime/atomic.TestStorepNoWB
export function test_storep_no_wb(mutable t: &testing::T) {
    let mutable p: [&integer; 2] = ([&integer; 2])::zero()
    for i in 0..<p.length() {
        atomic::storep_no_wb((&p[i]) as unsafe::Pointer, (&integer::zero()) as unsafe::Pointer)
    }
    if p[0] == p[1] {
        t.error("Bad escape analysis of StorepNoWB")
    }
}
