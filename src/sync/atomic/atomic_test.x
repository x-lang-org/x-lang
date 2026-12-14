// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/sync/atomic/atomic_test.go
module atomic_test

import fmt
import reflect
import runtime
import runtime.debug
import strings
import sync.atomic as .
import testing
import unsafe

const MAGIC32 = 0xdedbeef

const MAGIC64 = 0xdeddeadbeefbeef

//go:linkname test_swap_int32 sync/atomic.TestSwapInt32
export function test_swap_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: int32 = 0
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            let k = swap_int32(&x.i, delta)
            if x.i != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_swap_int32_method sync/atomic.TestSwapInt32Method
export function test_swap_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: int32 = 0
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            let k = x.i.swap(delta)
            if x.i.load() != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_swap_uint32 sync/atomic.TestSwapUint32
export function test_swap_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: uint32 = 0
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            let k = swap_uint32(&x.i, delta)
            if x.i != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_swap_uint32_method sync/atomic.TestSwapUint32Method
export function test_swap_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: uint32 = 0
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            let k = x.i.swap(delta)
            if x.i.load() != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_swap_int64 sync/atomic.TestSwapInt64
export function test_swap_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable j: int64 = 0
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            let k = swap_int64(&x.i, delta)
            if x.i != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_swap_int64_method sync/atomic.TestSwapInt64Method
export function test_swap_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable j: int64 = 0
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            let k = x.i.swap(delta)
            if x.i.load() != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_swap_uint64 sync/atomic.TestSwapUint64
export function test_swap_uint64(mutable t: &testing::T) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable j: uint64 = 0
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            let k = swap_uint64(&x.i, delta)
            if x.i != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_swap_uint64_method sync/atomic.TestSwapUint64Method
export function test_swap_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable j: uint64 = 0
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            let k = x.i.swap(delta)
            if x.i.load() != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_swap_uintptr sync/atomic.TestSwapUintptr
export function test_swap_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: uintptr = 0
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            let k = swap_uintptr(&x.i, delta)
            if x.i != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_swap_uintptr_method sync/atomic.TestSwapUintptrMethod
export function test_swap_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: uintptr = 0
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            let k = x.i.swap(delta)
            if x.i.load() != delta or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            j = delta
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

let mutable global: [byte; 1024]

//go:linkname test_pointers sync/atomic.testPointers
function test_pointers() -> [unsafe::Pointer] {
    let mutable pointers: [unsafe::Pointer] = nil
    {
        let mutable i = 0
        while i < 10 {
            pointers = pointers.appending((&global[(1 << i) - 1]) as unsafe::Pointer)
            i += 1
        }
    }
    pointers = pointers.appending((&byte::zero()) as unsafe::Pointer)
    pointers = pointers.appending(nil)
    return pointers
}

//go:linkname test_swap_pointer sync/atomic.TestSwapPointer
export function test_swap_pointer(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: unsafe::Pointer, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: unsafe::Pointer = nil
    for p in test_pointers() {
        let k = swap_pointer(&x.i, p)
        if x.i != p or k != j {
            t.fatalf("p=%p i=%p j=%p k=%p", p, x.i, j, k)
        }
        j = p
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_swap_pointer_method sync/atomic.TestSwapPointerMethod
export function test_swap_pointer_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Pointer<byte>, after: uintptr } = struct { before: uintptr, i: atomic::Pointer<byte>, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: &byte = nil
    for p in test_pointers() {
        let p = p as &byte
        let k = x.i.swap(p)
        if x.i.load() != p or k != j {
            t.fatalf("p=%p i=%p j=%p k=%p", p, x.i.load(), j, k)
        }
        j = p
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_add_int32 sync/atomic.TestAddInt32
export function test_add_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: int32 = 0
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            let k = add_int32(&x.i, delta)
            j += delta
            if x.i != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_add_int32_method sync/atomic.TestAddInt32Method
export function test_add_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: int32 = 0
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            let k = x.i.add(delta)
            j += delta
            if x.i.load() != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_add_uint32 sync/atomic.TestAddUint32
export function test_add_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: uint32 = 0
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            let k = add_uint32(&x.i, delta)
            j += delta
            if x.i != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_add_uint32_method sync/atomic.TestAddUint32Method
export function test_add_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: uint32 = 0
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            let k = x.i.add(delta)
            j += delta
            if x.i.load() != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_add_int64 sync/atomic.TestAddInt64
export function test_add_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable j: int64 = 0
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            let k = add_int64(&x.i, delta)
            j += delta
            if x.i != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_add_int64_method sync/atomic.TestAddInt64Method
export function test_add_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable j: int64 = 0
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            let k = x.i.add(delta)
            j += delta
            if x.i.load() != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_add_uint64 sync/atomic.TestAddUint64
export function test_add_uint64(mutable t: &testing::T) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable j: uint64 = 0
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            let k = add_uint64(&x.i, delta)
            j += delta
            if x.i != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_add_uint64_method sync/atomic.TestAddUint64Method
export function test_add_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable j: uint64 = 0
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            let k = x.i.add(delta)
            j += delta
            if x.i.load() != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_add_uintptr sync/atomic.TestAddUintptr
export function test_add_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: uintptr = 0
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            let k = add_uintptr(&x.i, delta)
            j += delta
            if x.i != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i, j, k)
            }
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_add_uintptr_method sync/atomic.TestAddUintptrMethod
export function test_add_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: uintptr = 0
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            let k = x.i.add(delta)
            j += delta
            if x.i.load() != j or k != j {
                t.fatalf("delta=%d i=%d j=%d k=%d", delta, x.i.load(), j, k)
            }
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_and_int32 sync/atomic.TestAndInt32
export function test_and_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    x.i = -1
    let mutable j = x.i
    {
        let mutable mask = 1 as int32
        while mask != 0 {
            let old = x.i
            let k = and_int32(&x.i, ~mask)
            j &= ~mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_and_int32_method sync/atomic.TestAndInt32Method
export function test_and_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    x.i.store(-1)
    let mutable j = x.i.load()
    {
        let mutable mask = 1 as int32
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.and(~mask)
            j &= ~mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_and_uint32 sync/atomic.TestAndUint32
export function test_and_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    x.i = 0xffffffff
    let mutable j = x.i
    {
        let mutable mask = 1 as uint32
        while mask != 0 {
            let old = x.i
            let k = and_uint32(&x.i, ~mask)
            j &= ~mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_and_uint32_method sync/atomic.TestAndUint32Method
export function test_and_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    x.i.store(0xffffffff)
    let mutable j = x.i.load()
    {
        let mutable mask = 1 as uint32
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.and(~mask)
            j &= ~mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_and_int64 sync/atomic.TestAndInt64
export function test_and_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    x.i = -1
    let mutable j = x.i
    {
        let mutable mask = 1 as int64
        while mask != 0 {
            let old = x.i
            let k = and_int64(&x.i, ~mask)
            j &= ~mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_and_int64_method sync/atomic.TestAndInt64Method
export function test_and_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    x.i.store(-1)
    let mutable j = x.i.load()
    {
        let mutable mask = 1 as int64
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.and(~mask)
            j &= ~mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_and_uint64 sync/atomic.TestAndUint64
export function test_and_uint64(mutable t: &testing::T) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    x.i = 0xfffffffffffffff
    let mutable j = x.i
    {
        let mutable mask = 1 as uint64
        while mask != 0 {
            let old = x.i
            let k = and_uint64(&x.i, ~mask)
            j &= ~mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_and_uint64_method sync/atomic.TestAndUint64Method
export function test_and_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    x.i.store(0xfffffffffffffff)
    let mutable j = x.i.load()
    {
        let mutable mask = 1 as uint64
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.and(~mask)
            j &= ~mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_and_uintptr sync/atomic.TestAndUintptr
export function test_and_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    x.i = ~(0 as uintptr)
    let mutable j = x.i
    {
        let mutable mask = 1 as uintptr
        while mask != 0 {
            let old = x.i
            let k = and_uintptr(&x.i, ~mask)
            j &= ~mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_and_uintptr_method sync/atomic.TestAndUintptrMethod
export function test_and_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    x.i.store(~(0 as uintptr))
    let mutable j = x.i.load()
    {
        let mutable mask = 1 as uintptr
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.and(~mask)
            j &= ~mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_or_int32 sync/atomic.TestOrInt32
export function test_or_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: int32 = 0
    {
        let mutable mask = 1 as int32
        while mask != 0 {
            let old = x.i
            let k = or_int32(&x.i, mask)
            j |= mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_or_int32_method sync/atomic.TestOrInt32Method
export function test_or_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: int32 = 0
    {
        let mutable mask = 1 as int32
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.or(mask)
            j |= mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_or_uint32 sync/atomic.TestOrUint32
export function test_or_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: uint32 = 0
    {
        let mutable mask = 1 as uint32
        while mask != 0 {
            let old = x.i
            let k = or_uint32(&x.i, mask)
            j |= mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_or_uint32_method sync/atomic.TestOrUint32Method
export function test_or_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable j: uint32 = 0
    {
        let mutable mask = 1 as uint32
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.or(mask)
            j |= mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_or_int64 sync/atomic.TestOrInt64
export function test_or_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable j: int64 = 0
    {
        let mutable mask = 1 as int64
        while mask != 0 {
            let old = x.i
            let k = or_int64(&x.i, mask)
            j |= mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_or_int64_method sync/atomic.TestOrInt64Method
export function test_or_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable j: int64 = 0
    {
        let mutable mask = 1 as int64
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.or(mask)
            j |= mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_or_uint64 sync/atomic.TestOrUint64
export function test_or_uint64(mutable t: &testing::T) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable j: uint64 = 0
    {
        let mutable mask = 1 as uint64
        while mask != 0 {
            let old = x.i
            let k = or_uint64(&x.i, mask)
            j |= mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_or_uint64_method sync/atomic.TestOrUint64Method
export function test_or_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable j: uint64 = 0
    {
        let mutable mask = 1 as uint64
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.or(mask)
            j |= mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_or_uintptr sync/atomic.TestOrUintptr
export function test_or_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: uintptr = 0
    {
        let mutable mask = 1 as uintptr
        while mask != 0 {
            let old = x.i
            let k = or_uintptr(&x.i, mask)
            j |= mask
            if x.i != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i, j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_or_uintptr_method sync/atomic.TestOrUintptrMethod
export function test_or_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable j: uintptr = 0
    {
        let mutable mask = 1 as uintptr
        while mask != 0 {
            let old = x.i.load()
            let k = x.i.or(mask)
            j |= mask
            if x.i.load() != j or k != old {
                t.fatalf("mask=%d i=%d j=%d k=%d old=%d", mask, x.i.load(), j, k, old)
            }
            mask <<= 1
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_compare_and_swap_int32 sync/atomic.TestCompareAndSwapInt32
export function test_compare_and_swap_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    {
        let mutable val = 1 as int32
        while val + val > val {
            x.i = val
            if not compare_and_swap_int32(&x.i, val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            x.i = val + 1
            if compare_and_swap_int32(&x.i, val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            val += val
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_compare_and_swap_int32_method sync/atomic.TestCompareAndSwapInt32Method
export function test_compare_and_swap_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    {
        let mutable val = 1 as int32
        while val + val > val {
            x.i.store(val)
            if not x.i.compare_and_swap(val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            x.i.store(val + 1)
            if x.i.compare_and_swap(val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            val += val
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_compare_and_swap_uint32 sync/atomic.TestCompareAndSwapUint32
export function test_compare_and_swap_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    {
        let mutable val = 1 as uint32
        while val + val > val {
            x.i = val
            if not compare_and_swap_uint32(&x.i, val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            x.i = val + 1
            if compare_and_swap_uint32(&x.i, val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            val += val
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_compare_and_swap_uint32_method sync/atomic.TestCompareAndSwapUint32Method
export function test_compare_and_swap_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    {
        let mutable val = 1 as uint32
        while val + val > val {
            x.i.store(val)
            if not x.i.compare_and_swap(val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            x.i.store(val + 1)
            if x.i.compare_and_swap(val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            val += val
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_compare_and_swap_int64 sync/atomic.TestCompareAndSwapInt64
export function test_compare_and_swap_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    {
        let mutable val = 1 as int64
        while val + val > val {
            x.i = val
            if not compare_and_swap_int64(&x.i, val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            x.i = val + 1
            if compare_and_swap_int64(&x.i, val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            val += val
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_compare_and_swap_int64_method sync/atomic.TestCompareAndSwapInt64Method
export function test_compare_and_swap_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    {
        let mutable val = 1 as int64
        while val + val > val {
            x.i.store(val)
            if not x.i.compare_and_swap(val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            x.i.store(val + 1)
            if x.i.compare_and_swap(val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            val += val
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_compare_and_swap_uint64_inner sync/atomic.testCompareAndSwapUint64
function test_compare_and_swap_uint64_inner(mutable t: &testing::T, cas: (&uint64, uint64, uint64) -> boolean) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    {
        let mutable val = 1 as uint64
        while val + val > val {
            x.i = val
            if not cas(&x.i, val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            x.i = val + 1
            if cas(&x.i, val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            val += val
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_compare_and_swap_uint64 sync/atomic.TestCompareAndSwapUint64
export function test_compare_and_swap_uint64(t: &testing::T) {
    test_compare_and_swap_uint64_inner(t, compare_and_swap_uint64)
}

//go:linkname test_compare_and_swap_uint64_method sync/atomic.TestCompareAndSwapUint64Method
export function test_compare_and_swap_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    {
        let mutable val = 1 as uint64
        while val + val > val {
            x.i.store(val)
            if not x.i.compare_and_swap(val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            x.i.store(val + 1)
            if x.i.compare_and_swap(val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            val += val
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_compare_and_swap_uintptr sync/atomic.TestCompareAndSwapUintptr
export function test_compare_and_swap_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    {
        let mutable val = 1 as uintptr
        while val + val > val {
            x.i = val
            if not compare_and_swap_uintptr(&x.i, val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            x.i = val + 1
            if compare_and_swap_uintptr(&x.i, val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i, val + 1)
            }
            val += val
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_compare_and_swap_uintptr_method sync/atomic.TestCompareAndSwapUintptrMethod
export function test_compare_and_swap_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    {
        let mutable val = 1 as uintptr
        while val + val > val {
            x.i.store(val)
            if not x.i.compare_and_swap(val, val + 1) {
                t.fatalf("should have swapped %#x %#x", val, val + 1)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            x.i.store(val + 1)
            if x.i.compare_and_swap(val, val + 2) {
                t.fatalf("should not have swapped %#x %#x", val, val + 2)
            }
            if x.i.load() != val + 1 {
                t.fatalf("wrong x.i after swap: x.i=%#x val+1=%#x", x.i.load(), val + 1)
            }
            val += val
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr as uintptr, magicptr as uintptr)
    }
}

//go:linkname test_compare_and_swap_pointer sync/atomic.TestCompareAndSwapPointer
export function test_compare_and_swap_pointer(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: unsafe::Pointer, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let q = (&byte::zero()) as unsafe::Pointer
    for p in test_pointers() {
        x.i = p
        if not compare_and_swap_pointer(&x.i, p, q) {
            t.fatalf("should have swapped %p %p", p, q)
        }
        if x.i != q {
            t.fatalf("wrong x.i after swap: x.i=%p want %p", x.i, q)
        }
        if compare_and_swap_pointer(&x.i, p, nil) {
            t.fatalf("should not have swapped %p nil", p)
        }
        if x.i != q {
            t.fatalf("wrong x.i after swap: x.i=%p want %p", x.i, q)
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_compare_and_swap_pointer_method sync/atomic.TestCompareAndSwapPointerMethod
export function test_compare_and_swap_pointer_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Pointer<byte>, after: uintptr } = struct { before: uintptr, i: atomic::Pointer<byte>, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let q = &byte::zero()
    for p in test_pointers() {
        let p = p as &byte
        x.i.store(p)
        if not x.i.compare_and_swap(p, q) {
            t.fatalf("should have swapped %p %p", p, q)
        }
        if x.i.load() != q {
            t.fatalf("wrong x.i after swap: x.i=%p want %p", x.i.load(), q)
        }
        if x.i.compare_and_swap(p, nil) {
            t.fatalf("should not have swapped %p nil", p)
        }
        if x.i.load() != q {
            t.fatalf("wrong x.i after swap: x.i=%p want %p", x.i.load(), q)
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_load_int32 sync/atomic.TestLoadInt32
export function test_load_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            let k = load_int32(&x.i)
            if k != x.i {
                t.fatalf("delta=%d i=%d k=%d", delta, x.i, k)
            }
            x.i += delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_load_int32_method sync/atomic.TestLoadInt32Method
export function test_load_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable want = 0 as int32
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            let k = x.i.load()
            if k != want {
                t.fatalf("delta=%d i=%d k=%d want=%d", delta, x.i.load(), k, want)
            }
            x.i.store(k + delta)
            want = k + delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_load_uint32 sync/atomic.TestLoadUint32
export function test_load_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            let k = load_uint32(&x.i)
            if k != x.i {
                t.fatalf("delta=%d i=%d k=%d", delta, x.i, k)
            }
            x.i += delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_load_uint32_method sync/atomic.TestLoadUint32Method
export function test_load_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable want = 0 as uint32
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            let k = x.i.load()
            if k != want {
                t.fatalf("delta=%d i=%d k=%d want=%d", delta, x.i.load(), k, want)
            }
            x.i.store(k + delta)
            want = k + delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_load_int64 sync/atomic.TestLoadInt64
export function test_load_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            let k = load_int64(&x.i)
            if k != x.i {
                t.fatalf("delta=%d i=%d k=%d", delta, x.i, k)
            }
            x.i += delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_load_int64_method sync/atomic.TestLoadInt64Method
export function test_load_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable want = 0 as int64
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            let k = x.i.load()
            if k != want {
                t.fatalf("delta=%d i=%d k=%d want=%d", delta, x.i.load(), k, want)
            }
            x.i.store(k + delta)
            want = k + delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_load_uint64 sync/atomic.TestLoadUint64
export function test_load_uint64(mutable t: &testing::T) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            let k = load_uint64(&x.i)
            if k != x.i {
                t.fatalf("delta=%d i=%d k=%d", delta, x.i, k)
            }
            x.i += delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_load_uint64_method sync/atomic.TestLoadUint64Method
export function test_load_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable want = 0 as uint64
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            let k = x.i.load()
            if k != want {
                t.fatalf("delta=%d i=%d k=%d want=%d", delta, x.i.load(), k, want)
            }
            x.i.store(k + delta)
            want = k + delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_load_uintptr sync/atomic.TestLoadUintptr
export function test_load_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            let k = load_uintptr(&x.i)
            if k != x.i {
                t.fatalf("delta=%d i=%d k=%d", delta, x.i, k)
            }
            x.i += delta
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_load_uintptr_method sync/atomic.TestLoadUintptrMethod
export function test_load_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable want = 0 as uintptr
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            let k = x.i.load()
            if k != want {
                t.fatalf("delta=%d i=%d k=%d want=%d", delta, x.i.load(), k, want)
            }
            x.i.store(k + delta)
            want = k + delta
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_load_pointer sync/atomic.TestLoadPointer
export function test_load_pointer(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: unsafe::Pointer, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    for p in test_pointers() {
        x.i = p
        let k = load_pointer(&x.i)
        if k != p {
            t.fatalf("p=%x k=%x", p, k)
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_load_pointer_method sync/atomic.TestLoadPointerMethod
export function test_load_pointer_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Pointer<byte>, after: uintptr } = struct { before: uintptr, i: atomic::Pointer<byte>, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    for p in test_pointers() {
        let p = p as &byte
        x.i.store(p)
        let k = x.i.load()
        if k != p {
            t.fatalf("p=%x k=%x", p, k)
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_store_int32 sync/atomic.TestStoreInt32
export function test_store_int32(mutable t: &testing::T) {
    let mutable x = struct { before: int32, i: int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable v = 0 as int32
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            store_int32(&x.i, v)
            if x.i != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i, v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_store_int32_method sync/atomic.TestStoreInt32Method
export function test_store_int32_method(mutable t: &testing::T) {
    let mutable x: struct { before: int32, i: Int32, after: int32 } = struct { before: int32, i: atomic::Int32, after: int32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable v = 0 as int32
    {
        let mutable delta = 1 as int32
        while delta + delta > delta {
            x.i.store(v)
            if x.i.load() != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i.load(), v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_store_uint32 sync/atomic.TestStoreUint32
export function test_store_uint32(mutable t: &testing::T) {
    let mutable x = struct { before: uint32, i: uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable v = 0 as uint32
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            store_uint32(&x.i, v)
            if x.i != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i, v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_store_uint32_method sync/atomic.TestStoreUint32Method
export function test_store_uint32_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint32, i: Uint32, after: uint32 } = struct { before: uint32, i: atomic::Uint32, after: uint32 } {}
    x.before = MAGIC32
    x.after = MAGIC32
    let mutable v = 0 as uint32
    {
        let mutable delta = 1 as uint32
        while delta + delta > delta {
            x.i.store(v)
            if x.i.load() != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i.load(), v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != MAGIC32 or x.after != MAGIC32 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, MAGIC32, MAGIC32)
    }
}

//go:linkname test_store_int64 sync/atomic.TestStoreInt64
export function test_store_int64(mutable t: &testing::T) {
    let mutable x = struct { before: int64, i: int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable v = 0 as int64
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            store_int64(&x.i, v)
            if x.i != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i, v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_store_int64_method sync/atomic.TestStoreInt64Method
export function test_store_int64_method(mutable t: &testing::T) {
    let mutable x: struct { before: int64, i: Int64, after: int64 } = struct { before: int64, i: atomic::Int64, after: int64 } {}
    let magic64 = MAGIC64 as int64
    x.before = magic64
    x.after = magic64
    let mutable v = 0 as int64
    {
        let mutable delta = 1 as int64
        while delta + delta > delta {
            x.i.store(v)
            if x.i.load() != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i.load(), v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_store_uint64 sync/atomic.TestStoreUint64
export function test_store_uint64(mutable t: &testing::T) {
    let mutable x = struct { before: uint64, i: uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable v = 0 as uint64
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            store_uint64(&x.i, v)
            if x.i != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i, v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_store_uint64_method sync/atomic.TestStoreUint64Method
export function test_store_uint64_method(mutable t: &testing::T) {
    let mutable x: struct { before: uint64, i: Uint64, after: uint64 } = struct { before: uint64, i: atomic::Uint64, after: uint64 } {}
    let magic64 = MAGIC64 as uint64
    x.before = magic64
    x.after = magic64
    let mutable v = 0 as uint64
    {
        let mutable delta = 1 as uint64
        while delta + delta > delta {
            x.i.store(v)
            if x.i.load() != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i.load(), v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != magic64 or x.after != magic64 {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magic64, magic64)
    }
}

//go:linkname test_store_uintptr sync/atomic.TestStoreUintptr
export function test_store_uintptr(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable v = 0 as uintptr
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            store_uintptr(&x.i, v)
            if x.i != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i, v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_store_uintptr_method sync/atomic.TestStoreUintptrMethod
export function test_store_uintptr_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Uintptr, after: uintptr } = struct { before: uintptr, i: atomic::Uintptr, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    let mutable v = 0 as uintptr
    {
        let mutable delta = 1 as uintptr
        while delta + delta > delta {
            x.i.store(v)
            if x.i.load() != v {
                t.fatalf("delta=%d i=%d v=%d", delta, x.i.load(), v)
            }
            v += delta
            delta += delta
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_store_pointer sync/atomic.TestStorePointer
export function test_store_pointer(mutable t: &testing::T) {
    let mutable x = struct { before: uintptr, i: unsafe::Pointer, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    for p in test_pointers() {
        store_pointer(&x.i, p)
        if x.i != p {
            t.fatalf("x.i=%p p=%p", x.i, p)
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

//go:linkname test_store_pointer_method sync/atomic.TestStorePointerMethod
export function test_store_pointer_method(mutable t: &testing::T) {
    let mutable x: struct { before: uintptr, i: Pointer<byte>, after: uintptr } = struct { before: uintptr, i: atomic::Pointer<byte>, after: uintptr } {}
    let m: uint64 = MAGIC64
    let magicptr = m as uintptr
    x.before = magicptr
    x.after = magicptr
    for p in test_pointers() {
        let p = p as &byte
        x.i.store(p)
        if x.i.load() != p {
            t.fatalf("x.i=%p p=%p", x.i.load(), p)
        }
    }
    if x.before != magicptr or x.after != magicptr {
        t.fatalf("wrong magic: %#x _ %#x != %#x _ %#x", x.before, x.after, magicptr, magicptr)
    }
}

let hammer32 = {
    "SwapInt32": hammer_swap_int32,
    "SwapUint32": hammer_swap_uint32,
    "SwapUintptr": hammer_swap_uintptr32,
    "AddInt32": hammer_add_int32,
    "AddUint32": hammer_add_uint32,
    "AddUintptr": hammer_add_uintptr32,
    "CompareAndSwapInt32": hammer_compare_and_swap_int32,
    "CompareAndSwapUint32": hammer_compare_and_swap_uint32,
    "CompareAndSwapUintptr": hammer_compare_and_swap_uintptr32,
    "SwapInt32Method": hammer_swap_int32_method,
    "SwapUint32Method": hammer_swap_uint32_method,
    "SwapUintptrMethod": hammer_swap_uintptr32_method,
    "AddInt32Method": hammer_add_int32_method,
    "AddUint32Method": hammer_add_uint32_method,
    "AddUintptrMethod": hammer_add_uintptr32_method,
    "CompareAndSwapInt32Method": hammer_compare_and_swap_int32_method,
    "CompareAndSwapUint32Method": hammer_compare_and_swap_uint32_method,
    "CompareAndSwapUintptrMethod": hammer_compare_and_swap_uintptr32_method,
}

function init() {
    let v: uint64 = 1 << 50
    if v as uintptr != 0 {
        hammer32.remove("SwapUintptr")
        hammer32.remove("AddUintptr")
        hammer32.remove("CompareAndSwapUintptr")
        hammer32.remove("SwapUintptrMethod")
        hammer32.remove("AddUintptrMethod")
        hammer32.remove("CompareAndSwapUintptrMethod")
    }
}

//go:linkname hammer_swap_int32 sync/atomic.hammerSwapInt32
function hammer_swap_int32(uaddr: &uint32, mutable count: integer) {
    let addr = uaddr as unsafe::Pointer as &int32
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint32) << 16) | ((((seed + i) as uint32) << 16) >> 16)
            let old = swap_int32(addr, new as int32) as uint32
            if old >> 16 != (old << 16) >> 16 {
                panic(fmt::sprintf("SwapInt32 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_int32_method sync/atomic.hammerSwapInt32Method
function hammer_swap_int32_method(uaddr: &uint32, mutable count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Int32
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint32) << 16) | ((((seed + i) as uint32) << 16) >> 16)
            let old = addr.swap(new as int32) as uint32
            if old >> 16 != (old << 16) >> 16 {
                panic(fmt::sprintf("SwapInt32 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_uint32 sync/atomic.hammerSwapUint32
function hammer_swap_uint32(addr: &uint32, mutable count: integer) {
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint32) << 16) | ((((seed + i) as uint32) << 16) >> 16)
            let old = swap_uint32(addr, new)
            if old >> 16 != (old << 16) >> 16 {
                panic(fmt::sprintf("SwapUint32 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_uint32_method sync/atomic.hammerSwapUint32Method
function hammer_swap_uint32_method(uaddr: &uint32, mutable count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uint32
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint32) << 16) | ((((seed + i) as uint32) << 16) >> 16)
            let old = addr.swap(new)
            if old >> 16 != (old << 16) >> 16 {
                panic(fmt::sprintf("SwapUint32 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_uintptr32 sync/atomic.hammerSwapUintptr32
function hammer_swap_uintptr32(uaddr: &uint32, mutable count: integer) {
    let addr = uaddr as unsafe::Pointer as &uintptr
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uintptr) << 16) | ((((seed + i) as uintptr) << 16) >> 16)
            let old = swap_uintptr(addr, new)
            if old >> 16 != (old << 16) >> 16 {
                panic(fmt::sprintf("SwapUintptr is not atomic: %#08x", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_uintptr32_method sync/atomic.hammerSwapUintptr32Method
function hammer_swap_uintptr32_method(uaddr: &uint32, mutable count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uintptr
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uintptr) << 16) | ((((seed + i) as uintptr) << 16) >> 16)
            let old = addr.swap(new)
            if old >> 16 != (old << 16) >> 16 {
                panic(fmt::sprintf("Uintptr.Swap is not atomic: %#08x", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_add_int32 sync/atomic.hammerAddInt32
function hammer_add_int32(uaddr: &uint32, count: integer) {
    let addr = uaddr as unsafe::Pointer as &int32
    {
        let mutable i = 0
        while i < count {
            add_int32(addr, 1)
            i += 1
        }
    }
}

//go:linkname hammer_add_int32_method sync/atomic.hammerAddInt32Method
function hammer_add_int32_method(uaddr: &uint32, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Int32
    {
        let mutable i = 0
        while i < count {
            addr.add(1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uint32 sync/atomic.hammerAddUint32
function hammer_add_uint32(addr: &uint32, count: integer) {
    {
        let mutable i = 0
        while i < count {
            add_uint32(addr, 1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uint32_method sync/atomic.hammerAddUint32Method
function hammer_add_uint32_method(uaddr: &uint32, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uint32
    {
        let mutable i = 0
        while i < count {
            addr.add(1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uintptr32 sync/atomic.hammerAddUintptr32
function hammer_add_uintptr32(uaddr: &uint32, count: integer) {
    let addr = uaddr as unsafe::Pointer as &uintptr
    {
        let mutable i = 0
        while i < count {
            add_uintptr(addr, 1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uintptr32_method sync/atomic.hammerAddUintptr32Method
function hammer_add_uintptr32_method(uaddr: &uint32, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uintptr
    {
        let mutable i = 0
        while i < count {
            addr.add(1)
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_int32 sync/atomic.hammerCompareAndSwapInt32
function hammer_compare_and_swap_int32(uaddr: &uint32, count: integer) {
    let addr = uaddr as unsafe::Pointer as &int32
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = load_int32(addr)
                if compare_and_swap_int32(addr, v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_int32_method sync/atomic.hammerCompareAndSwapInt32Method
function hammer_compare_and_swap_int32_method(uaddr: &uint32, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Int32
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = addr.load()
                if addr.compare_and_swap(v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uint32 sync/atomic.hammerCompareAndSwapUint32
function hammer_compare_and_swap_uint32(addr: &uint32, count: integer) {
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = load_uint32(addr)
                if compare_and_swap_uint32(addr, v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uint32_method sync/atomic.hammerCompareAndSwapUint32Method
function hammer_compare_and_swap_uint32_method(uaddr: &uint32, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uint32
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = addr.load()
                if addr.compare_and_swap(v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uintptr32 sync/atomic.hammerCompareAndSwapUintptr32
function hammer_compare_and_swap_uintptr32(uaddr: &uint32, count: integer) {
    let addr = uaddr as unsafe::Pointer as &uintptr
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = load_uintptr(addr)
                if compare_and_swap_uintptr(addr, v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uintptr32_method sync/atomic.hammerCompareAndSwapUintptr32Method
function hammer_compare_and_swap_uintptr32_method(uaddr: &uint32, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uintptr
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = addr.load()
                if addr.compare_and_swap(v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname test_hammer32 sync/atomic.TestHammer32
export function test_hammer32(mutable t: &testing::T) {
    const P = 4
    let mutable n = 100000
    if testing::short() {
        n = 1000
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(P))
    for (name, testf) in hammer32 {
        let c = Channel<integer>::new()
        let mutable val: uint32 = 0
        {
            let mutable i = 0
            while i < P {
                concurrently { function() {
                    defer function() {
                        {
                            let err = recover()
                            if err != nil {
                                t.error(assert_as<string>(err))
                            }
                        }
                        c.send(1)
                    }()
                    testf(&val, n)
                }() }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < P {
                c.receive()
                i += 1
            }
        }
        if not strings::has_prefix(name, "Swap") and val != (n as uint32) * P {
            t.fatalf("%s: val=%d want %d", name, val, n * P)
        }
    }
}

let hammer64 = {
    "SwapInt64": hammer_swap_int64,
    "SwapUint64": hammer_swap_uint64,
    "SwapUintptr": hammer_swap_uintptr64,
    "AddInt64": hammer_add_int64,
    "AddUint64": hammer_add_uint64,
    "AddUintptr": hammer_add_uintptr64,
    "CompareAndSwapInt64": hammer_compare_and_swap_int64,
    "CompareAndSwapUint64": hammer_compare_and_swap_uint64,
    "CompareAndSwapUintptr": hammer_compare_and_swap_uintptr64,
    "SwapInt64Method": hammer_swap_int64_method,
    "SwapUint64Method": hammer_swap_uint64_method,
    "SwapUintptrMethod": hammer_swap_uintptr64_method,
    "AddInt64Method": hammer_add_int64_method,
    "AddUint64Method": hammer_add_uint64_method,
    "AddUintptrMethod": hammer_add_uintptr64_method,
    "CompareAndSwapInt64Method": hammer_compare_and_swap_int64_method,
    "CompareAndSwapUint64Method": hammer_compare_and_swap_uint64_method,
    "CompareAndSwapUintptrMethod": hammer_compare_and_swap_uintptr64_method,
}

function init() {
    let v: uint64 = 1 << 50
    if v as uintptr == 0 {
        hammer64.remove("SwapUintptr")
        hammer64.remove("SwapUintptrMethod")
        hammer64.remove("AddUintptr")
        hammer64.remove("AddUintptrMethod")
        hammer64.remove("CompareAndSwapUintptr")
        hammer64.remove("CompareAndSwapUintptrMethod")
    }
}

//go:linkname hammer_swap_int64 sync/atomic.hammerSwapInt64
function hammer_swap_int64(uaddr: &uint64, mutable count: integer) {
    let addr = uaddr as unsafe::Pointer as &int64
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint64) << 32) | ((((seed + i) as uint64) << 32) >> 32)
            let old = swap_int64(addr, new as int64) as uint64
            if old >> 32 != (old << 32) >> 32 {
                panic(fmt::sprintf("SwapInt64 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_int64_method sync/atomic.hammerSwapInt64Method
function hammer_swap_int64_method(uaddr: &uint64, mutable count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Int64
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint64) << 32) | ((((seed + i) as uint64) << 32) >> 32)
            let old = addr.swap(new as int64) as uint64
            if old >> 32 != (old << 32) >> 32 {
                panic(fmt::sprintf("SwapInt64 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_uint64 sync/atomic.hammerSwapUint64
function hammer_swap_uint64(addr: &uint64, mutable count: integer) {
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint64) << 32) | ((((seed + i) as uint64) << 32) >> 32)
            let old = swap_uint64(addr, new)
            if old >> 32 != (old << 32) >> 32 {
                panic(fmt::sprintf("SwapUint64 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

//go:linkname hammer_swap_uint64_method sync/atomic.hammerSwapUint64Method
function hammer_swap_uint64_method(uaddr: &uint64, mutable count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uint64
    let seed = (&count) as unsafe::Pointer as uintptr as integer
    {
        let mutable i = 0
        while i < count {
            let new = (((seed + i) as uint64) << 32) | ((((seed + i) as uint64) << 32) >> 32)
            let old = addr.swap(new)
            if old >> 32 != (old << 32) >> 32 {
                panic(fmt::sprintf("SwapUint64 is not atomic: %v", old))
            }
            i += 1
        }
    }
}

const ARCH32 = unsafe::sizeof(0 as uintptr) == 4

//go:linkname hammer_swap_uintptr64 sync/atomic.hammerSwapUintptr64
function hammer_swap_uintptr64(uaddr: &uint64, mutable count: integer) {
    if not ARCH32 {
        let addr = uaddr as unsafe::Pointer as &uintptr
        let seed = (&count) as unsafe::Pointer as uintptr as integer
        {
            let mutable i = 0
            while i < count {
                let new = (((seed + i) as uintptr) << 32) | ((((seed + i) as uintptr) << 32) >> 32)
                let old = swap_uintptr(addr, new)
                if old >> 32 != (old << 32) >> 32 {
                    panic(fmt::sprintf("SwapUintptr is not atomic: %v", old))
                }
                i += 1
            }
        }
    }
}

//go:linkname hammer_swap_uintptr64_method sync/atomic.hammerSwapUintptr64Method
function hammer_swap_uintptr64_method(uaddr: &uint64, mutable count: integer) {
    if not ARCH32 {
        let mutable addr = uaddr as unsafe::Pointer as &Uintptr
        let seed = (&count) as unsafe::Pointer as uintptr as integer
        {
            let mutable i = 0
            while i < count {
                let new = (((seed + i) as uintptr) << 32) | ((((seed + i) as uintptr) << 32) >> 32)
                let old = addr.swap(new)
                if old >> 32 != (old << 32) >> 32 {
                    panic(fmt::sprintf("SwapUintptr is not atomic: %v", old))
                }
                i += 1
            }
        }
    }
}

//go:linkname hammer_add_int64 sync/atomic.hammerAddInt64
function hammer_add_int64(uaddr: &uint64, count: integer) {
    let addr = uaddr as unsafe::Pointer as &int64
    {
        let mutable i = 0
        while i < count {
            add_int64(addr, 1)
            i += 1
        }
    }
}

//go:linkname hammer_add_int64_method sync/atomic.hammerAddInt64Method
function hammer_add_int64_method(uaddr: &uint64, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Int64
    {
        let mutable i = 0
        while i < count {
            addr.add(1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uint64 sync/atomic.hammerAddUint64
function hammer_add_uint64(addr: &uint64, count: integer) {
    {
        let mutable i = 0
        while i < count {
            add_uint64(addr, 1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uint64_method sync/atomic.hammerAddUint64Method
function hammer_add_uint64_method(uaddr: &uint64, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uint64
    {
        let mutable i = 0
        while i < count {
            addr.add(1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uintptr64 sync/atomic.hammerAddUintptr64
function hammer_add_uintptr64(uaddr: &uint64, count: integer) {
    let addr = uaddr as unsafe::Pointer as &uintptr
    {
        let mutable i = 0
        while i < count {
            add_uintptr(addr, 1)
            i += 1
        }
    }
}

//go:linkname hammer_add_uintptr64_method sync/atomic.hammerAddUintptr64Method
function hammer_add_uintptr64_method(uaddr: &uint64, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uintptr
    {
        let mutable i = 0
        while i < count {
            addr.add(1)
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_int64 sync/atomic.hammerCompareAndSwapInt64
function hammer_compare_and_swap_int64(uaddr: &uint64, count: integer) {
    let addr = uaddr as unsafe::Pointer as &int64
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = load_int64(addr)
                if compare_and_swap_int64(addr, v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_int64_method sync/atomic.hammerCompareAndSwapInt64Method
function hammer_compare_and_swap_int64_method(uaddr: &uint64, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Int64
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = addr.load()
                if addr.compare_and_swap(v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uint64 sync/atomic.hammerCompareAndSwapUint64
function hammer_compare_and_swap_uint64(addr: &uint64, count: integer) {
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = load_uint64(addr)
                if compare_and_swap_uint64(addr, v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uint64_method sync/atomic.hammerCompareAndSwapUint64Method
function hammer_compare_and_swap_uint64_method(uaddr: &uint64, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uint64
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = addr.load()
                if addr.compare_and_swap(v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uintptr64 sync/atomic.hammerCompareAndSwapUintptr64
function hammer_compare_and_swap_uintptr64(uaddr: &uint64, count: integer) {
    let addr = uaddr as unsafe::Pointer as &uintptr
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = load_uintptr(addr)
                if compare_and_swap_uintptr(addr, v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname hammer_compare_and_swap_uintptr64_method sync/atomic.hammerCompareAndSwapUintptr64Method
function hammer_compare_and_swap_uintptr64_method(uaddr: &uint64, count: integer) {
    let mutable addr = uaddr as unsafe::Pointer as &Uintptr
    {
        let mutable i = 0
        while i < count {
            loop {
                let v = addr.load()
                if addr.compare_and_swap(v, v + 1) {
                    break
                }
            }
            i += 1
        }
    }
}

//go:linkname test_hammer64 sync/atomic.TestHammer64
export function test_hammer64(mutable t: &testing::T) {
    const P = 4
    let mutable n = 100000
    if testing::short() {
        n = 1000
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(P))
    for (name, testf) in hammer64 {
        let c = Channel<integer>::new()
        let mutable val: uint64 = 0
        {
            let mutable i = 0
            while i < P {
                concurrently { function() {
                    defer function() {
                        {
                            let err = recover()
                            if err != nil {
                                t.error(assert_as<string>(err))
                            }
                        }
                        c.send(1)
                    }()
                    testf(&val, n)
                }() }
                i += 1
            }
        }
        {
            let mutable i = 0
            while i < P {
                c.receive()
                i += 1
            }
        }
        if not strings::has_prefix(name, "Swap") and val != (n as uint64) * P {
            t.fatalf("%s: val=%d want %d", name, val, n * P)
        }
    }
}

//go:linkname hammer_store_load_int32 sync/atomic.hammerStoreLoadInt32
function hammer_store_load_int32(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &int32
    let v = load_int32(addr)
    let vlo = v & ((1 << 16) - 1)
    let vhi = v >> 16
    if vlo != vhi {
        t.fatalf("Int32: %#x != %#x", vlo, vhi)
    }
    let mutable new = v + 1 + (1 << 16)
    if vlo == 1e4 {
        new = 0
    }
    store_int32(addr, new)
}

//go:linkname hammer_store_load_int32_method sync/atomic.hammerStoreLoadInt32Method
function hammer_store_load_int32_method(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &int32
    let v = load_int32(addr)
    let vlo = v & ((1 << 16) - 1)
    let vhi = v >> 16
    if vlo != vhi {
        t.fatalf("Int32: %#x != %#x", vlo, vhi)
    }
    let mutable new = v + 1 + (1 << 16)
    if vlo == 1e4 {
        new = 0
    }
    store_int32(addr, new)
}

//go:linkname hammer_store_load_uint32 sync/atomic.hammerStoreLoadUint32
function hammer_store_load_uint32(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &uint32
    let v = load_uint32(addr)
    let vlo = v & ((1 << 16) - 1)
    let vhi = v >> 16
    if vlo != vhi {
        t.fatalf("Uint32: %#x != %#x", vlo, vhi)
    }
    let mutable new = v + 1 + (1 << 16)
    if vlo == 1e4 {
        new = 0
    }
    store_uint32(addr, new)
}

//go:linkname hammer_store_load_uint32_method sync/atomic.hammerStoreLoadUint32Method
function hammer_store_load_uint32_method(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let mutable addr = paddr as &Uint32
    let v = addr.load()
    let vlo = v & ((1 << 16) - 1)
    let vhi = v >> 16
    if vlo != vhi {
        t.fatalf("Uint32: %#x != %#x", vlo, vhi)
    }
    let mutable new = v + 1 + (1 << 16)
    if vlo == 1e4 {
        new = 0
    }
    addr.store(new)
}

//go:linkname hammer_store_load_int64 sync/atomic.hammerStoreLoadInt64
function hammer_store_load_int64(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &int64
    let v = load_int64(addr)
    let vlo = v & ((1 << 32) - 1)
    let vhi = v >> 32
    if vlo != vhi {
        t.fatalf("Int64: %#x != %#x", vlo, vhi)
    }
    let new = v + 1 + (1 << 32)
    store_int64(addr, new)
}

//go:linkname hammer_store_load_int64_method sync/atomic.hammerStoreLoadInt64Method
function hammer_store_load_int64_method(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let mutable addr = paddr as &Int64
    let v = addr.load()
    let vlo = v & ((1 << 32) - 1)
    let vhi = v >> 32
    if vlo != vhi {
        t.fatalf("Int64: %#x != %#x", vlo, vhi)
    }
    let new = v + 1 + (1 << 32)
    addr.store(new)
}

//go:linkname hammer_store_load_uint64 sync/atomic.hammerStoreLoadUint64
function hammer_store_load_uint64(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &uint64
    let v = load_uint64(addr)
    let vlo = v & ((1 << 32) - 1)
    let vhi = v >> 32
    if vlo != vhi {
        t.fatalf("Uint64: %#x != %#x", vlo, vhi)
    }
    let new = v + 1 + (1 << 32)
    store_uint64(addr, new)
}

//go:linkname hammer_store_load_uint64_method sync/atomic.hammerStoreLoadUint64Method
function hammer_store_load_uint64_method(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let mutable addr = paddr as &Uint64
    let v = addr.load()
    let vlo = v & ((1 << 32) - 1)
    let vhi = v >> 32
    if vlo != vhi {
        t.fatalf("Uint64: %#x != %#x", vlo, vhi)
    }
    let new = v + 1 + (1 << 32)
    addr.store(new)
}

//go:linkname hammer_store_load_uintptr sync/atomic.hammerStoreLoadUintptr
function hammer_store_load_uintptr(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &uintptr
    let v = load_uintptr(addr)
    let mutable new = v
    if ARCH32 {
        let vlo = v & ((1 << 16) - 1)
        let vhi = v >> 16
        if vlo != vhi {
            t.fatalf("Uintptr: %#x != %#x", vlo, vhi)
        }
        new = v + 1 + (1 << 16)
        if vlo == 1e4 {
            new = 0
        }
    } else {
        let vlo = v & ((1 << 32) - 1)
        let vhi = v >> 32
        if vlo != vhi {
            t.fatalf("Uintptr: %#x != %#x", vlo, vhi)
        }
        let inc = (1 + (1 << 32)) as uint64
        new = v + (inc as uintptr)
    }
    store_uintptr(addr, new)
}

//go:linkname hammer_store_load_uintptr_method sync/atomic.hammerStoreLoadUintptrMethod
//go:nocheckptr
function hammer_store_load_uintptr_method(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let mutable addr = paddr as &Uintptr
    let v = addr.load()
    let mutable new = v
    if ARCH32 {
        let vlo = v & ((1 << 16) - 1)
        let vhi = v >> 16
        if vlo != vhi {
            t.fatalf("Uintptr: %#x != %#x", vlo, vhi)
        }
        new = v + 1 + (1 << 16)
        if vlo == 1e4 {
            new = 0
        }
    } else {
        let vlo = v & ((1 << 32) - 1)
        let vhi = v >> 32
        if vlo != vhi {
            t.fatalf("Uintptr: %#x != %#x", vlo, vhi)
        }
        let inc = (1 + (1 << 32)) as uint64
        new = v + (inc as uintptr)
    }
    addr.store(new)
}

//go:linkname hammer_store_load_pointer sync/atomic.hammerStoreLoadPointer
// This code is just testing that LoadPointer/StorePointer operate
// atomically; it's not actually calculating pointers.
//go:nocheckptr
function hammer_store_load_pointer(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let addr = paddr as &unsafe::Pointer
    let v = load_pointer(addr) as uintptr
    let mutable new = v
    if ARCH32 {
        let vlo = v & ((1 << 16) - 1)
        let vhi = v >> 16
        if vlo != vhi {
            t.fatalf("Pointer: %#x != %#x", vlo, vhi)
        }
        new = v + 1 + (1 << 16)
        if vlo == 1e4 {
            new = 0
        }
    } else {
        let vlo = v & ((1 << 32) - 1)
        let vhi = v >> 32
        if vlo != vhi {
            t.fatalf("Pointer: %#x != %#x", vlo, vhi)
        }
        let inc = (1 + (1 << 32)) as uint64
        new = v + (inc as uintptr)
    }
    store_pointer(addr, new as unsafe::Pointer)
}

//go:linkname hammer_store_load_pointer_method sync/atomic.hammerStoreLoadPointerMethod
// This code is just testing that LoadPointer/StorePointer operate
// atomically; it's not actually calculating pointers.
//go:nocheckptr
function hammer_store_load_pointer_method(mutable t: &testing::T, paddr: unsafe::Pointer) {
    let mutable addr = paddr as &Pointer<byte>
    let v = addr.load() as unsafe::Pointer as uintptr
    let mutable new = v
    if ARCH32 {
        let vlo = v & ((1 << 16) - 1)
        let vhi = v >> 16
        if vlo != vhi {
            t.fatalf("Pointer: %#x != %#x", vlo, vhi)
        }
        new = v + 1 + (1 << 16)
        if vlo == 1e4 {
            new = 0
        }
    } else {
        let vlo = v & ((1 << 32) - 1)
        let vhi = v >> 32
        if vlo != vhi {
            t.fatalf("Pointer: %#x != %#x", vlo, vhi)
        }
        let inc = (1 + (1 << 32)) as uint64
        new = v + (inc as uintptr)
    }
    addr.store(new as unsafe::Pointer as &byte)
}

//go:linkname test_hammer_store_load sync/atomic.TestHammerStoreLoad
export function test_hammer_store_load(t: &testing::T) {
    let tests: [(&testing::T, unsafe::Pointer) -> unit] = [
        hammer_store_load_int32, hammer_store_load_uint32, hammer_store_load_uintptr,
        hammer_store_load_pointer, hammer_store_load_int32_method, hammer_store_load_uint32_method,
        hammer_store_load_uintptr_method, hammer_store_load_pointer_method,
        hammer_store_load_int64, hammer_store_load_uint64, hammer_store_load_int64_method,
        hammer_store_load_uint64_method
    ]
    let mutable n = 1e6 as integer
    if testing::short() {
        n = 1e4 as integer
    }
    const PROCS = 8
    defer runtime::gomaxprocs(runtime::gomaxprocs(PROCS))
    defer debug::set_gc_percent(debug::set_gc_percent(-1))
    runtime::gc()
    for tt in tests {
        let c = Channel<integer>::new()
        let mutable val: uint64 = 0
        {
            let mutable p = 0
            while p < PROCS {
                concurrently { function() {
                    {
                        let mutable i = 0
                        while i < n {
                            tt(t, (&val) as unsafe::Pointer)
                            i += 1
                        }
                    }
                    c.send(1)
                }() }
                p += 1
            }
        }
        {
            let mutable p = 0
            while p < PROCS {
                c.receive()
                p += 1
            }
        }
    }
}

//go:linkname test_store_load_seq_cst32 sync/atomic.TestStoreLoadSeqCst32
export function test_store_load_seq_cst32(mutable t: &testing::T) {
    if runtime::num_cpu() == 1 {
        t.skipf("Skipping test on %v processor machine", runtime::num_cpu())
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let mutable n = 1e3 as int32
    if testing::short() {
        n = 1e2 as int32
    }
    let c = Channel<boolean>::new(2)
    let mutable x = ([int32; 2])::zero()
    let mutable ack = ([[int32; 3]; 2]) { ([int32; 3]) { -1, -1, -1 }, ([int32; 3]) { -1, -1, -1 } }
    {
        let mutable p = 0
        while p < 2 {
            concurrently { function(me: integer) {
                let he = 1 - me
                {
                    let mutable i = 1 as int32
                    while i < n {
                        store_int32(&x[me], i)
                        let my = load_int32(&x[he])
                        store_int32(&ack[me][i % 3], my)
                        {
                            let mutable w = 1
                            while load_int32(&ack[he][i % 3]) == -1 {
                                if w % 1000 == 0 {
                                    runtime::gosched()
                                }
                                w += 1
                            }
                        }
                        let his = load_int32(&ack[he][i % 3])
                        if (my != i and my != i - 1) or (his != i and his != i - 1) {
                            t.errorf("invalid values: %d/%d (%d)", my, his, i)
                            break
                        }
                        if my != i and his != i {
                            t.errorf("store/load are not sequentially consistent: %d/%d (%d)", my, his, i)
                            break
                        }
                        store_int32(&ack[me][(i - 1) % 3], -1)
                        i += 1
                    }
                }
                c.send(true)
            }(p) }
            p += 1
        }
    }
    c.receive()
    c.receive()
}

//go:linkname test_store_load_seq_cst64 sync/atomic.TestStoreLoadSeqCst64
export function test_store_load_seq_cst64(mutable t: &testing::T) {
    if runtime::num_cpu() == 1 {
        t.skipf("Skipping test on %v processor machine", runtime::num_cpu())
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let mutable n = 1e3 as int64
    if testing::short() {
        n = 1e2 as int64
    }
    let c = Channel<boolean>::new(2)
    let mutable x = ([int64; 2])::zero()
    let mutable ack = ([[int64; 3]; 2]) { ([int64; 3]) { -1, -1, -1 }, ([int64; 3]) { -1, -1, -1 } }
    {
        let mutable p = 0
        while p < 2 {
            concurrently { function(me: integer) {
                let he = 1 - me
                {
                    let mutable i = 1 as int64
                    while i < n {
                        store_int64(&x[me], i)
                        let my = load_int64(&x[he])
                        store_int64(&ack[me][i % 3], my)
                        {
                            let mutable w = 1
                            while load_int64(&ack[he][i % 3]) == -1 {
                                if w % 1000 == 0 {
                                    runtime::gosched()
                                }
                                w += 1
                            }
                        }
                        let his = load_int64(&ack[he][i % 3])
                        if (my != i and my != i - 1) or (his != i and his != i - 1) {
                            t.errorf("invalid values: %d/%d (%d)", my, his, i)
                            break
                        }
                        if my != i and his != i {
                            t.errorf("store/load are not sequentially consistent: %d/%d (%d)", my, his, i)
                            break
                        }
                        store_int64(&ack[me][(i - 1) % 3], -1)
                        i += 1
                    }
                }
                c.send(true)
            }(p) }
            p += 1
        }
    }
    c.receive()
    c.receive()
}

//go:linkname test_store_load_rel_acq32 sync/atomic.TestStoreLoadRelAcq32
export function test_store_load_rel_acq32(mutable t: &testing::T) {
    if runtime::num_cpu() == 1 {
        t.skipf("Skipping test on %v processor machine", runtime::num_cpu())
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let mutable n = 1e3 as int32
    if testing::short() {
        n = 1e2 as int32
    }
    let c = Channel<boolean>::new(2)
    struct Data {
        signal: int32,
        pad1: [int8; 128],
        data1: int32,
        pad2: [int8; 128],
        data2: float32,
    }
    let mutable x = Data {}
    {
        let mutable p = 0 as int32
        while p < 2 {
            concurrently { function(p: int32) {
                {
                    let mutable i = 1 as int32
                    while i < n {
                        if (i + p) % 2 == 0 {
                            x.data1 = i
                            x.data2 = i as float32
                            store_int32(&x.signal, i)
                        } else {
                            {
                                let mutable w = 1
                                while load_int32(&x.signal) != i {
                                    if w % 1000 == 0 {
                                        runtime::gosched()
                                    }
                                    w += 1
                                }
                            }
                            let d1 = x.data1
                            let d2 = x.data2
                            if d1 != i or d2 != i as float32 {
                                t.errorf("incorrect data: %d/%g (%d)", d1, d2, i)
                                break
                            }
                        }
                        i += 1
                    }
                }
                c.send(true)
            }(p) }
            p += 1
        }
    }
    c.receive()
    c.receive()
}

//go:linkname test_store_load_rel_acq64 sync/atomic.TestStoreLoadRelAcq64
export function test_store_load_rel_acq64(mutable t: &testing::T) {
    if runtime::num_cpu() == 1 {
        t.skipf("Skipping test on %v processor machine", runtime::num_cpu())
    }
    defer runtime::gomaxprocs(runtime::gomaxprocs(4))
    let mutable n = 1e3 as int64
    if testing::short() {
        n = 1e2 as int64
    }
    let c = Channel<boolean>::new(2)
    struct Data {
        signal: int64,
        pad1: [int8; 128],
        data1: int64,
        pad2: [int8; 128],
        data2: float,
    }
    let mutable x = Data {}
    {
        let mutable p = 0 as int64
        while p < 2 {
            concurrently { function(p: int64) {
                {
                    let mutable i = 1 as int64
                    while i < n {
                        if (i + p) % 2 == 0 {
                            x.data1 = i
                            x.data2 = i as float
                            store_int64(&x.signal, i)
                        } else {
                            {
                                let mutable w = 1
                                while load_int64(&x.signal) != i {
                                    if w % 1000 == 0 {
                                        runtime::gosched()
                                    }
                                    w += 1
                                }
                            }
                            let d1 = x.data1
                            let d2 = x.data2
                            if d1 != i or d2 != i as float {
                                t.errorf("incorrect data: %d/%g (%d)", d1, d2, i)
                                break
                            }
                        }
                        i += 1
                    }
                }
                c.send(true)
            }(p) }
            p += 1
        }
    }
    c.receive()
    c.receive()
}

//go:linkname should_panic sync/atomic.shouldPanic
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

//go:linkname test_unaligned64 sync/atomic.TestUnaligned64
export function test_unaligned64(mutable t: &testing::T) {
    if not ARCH32 {
        t.skip("test only runs on 32-bit systems")
    }
    let mutable x = ([uint32])::with_length(4)
    let p = (&x[1]) as unsafe::Pointer as &uint64
    should_panic(t, "LoadUint64", function() {
        load_uint64(p)
    })
    should_panic(t, "LoadUint64Method", function() {
        (p as unsafe::Pointer as &Uint64).load()
    })
    should_panic(t, "StoreUint64", function() {
        store_uint64(p, 1)
    })
    should_panic(t, "StoreUint64Method", function() {
        (p as unsafe::Pointer as &Uint64).store(1)
    })
    should_panic(t, "CompareAndSwapUint64", function() {
        compare_and_swap_uint64(p, 1, 2)
    })
    should_panic(t, "CompareAndSwapUint64Method", function() {
        (p as unsafe::Pointer as &Uint64).compare_and_swap(1, 2)
    })
    should_panic(t, "AddUint64", function() {
        add_uint64(p, 3)
    })
    should_panic(t, "AddUint64Method", function() {
        (p as unsafe::Pointer as &Uint64).add(3)
    })
}

//go:linkname test_auto_aligned64 sync/atomic.TestAutoAligned64
export function test_auto_aligned64(mutable t: &testing::T) {
    let mutable signed: struct { _uint32: uint32, i: Int64 } = struct { _uint32: uint32, i: atomic::Int64 } {}
    {
        let o = reflect::type_of(&signed).elem().field(1).offset
        if o != 8 {
            t.fatalf("Int64 offset = %d, want 8", o)
        }
    }
    {
        let p = reflect::value_of(&signed).elem().field(1).addr().pointer()
        if p & 7 != 0 {
            t.fatalf("Int64 pointer = %#x, want 8-aligned", p)
        }
    }
    let mutable unsigned: struct { _uint32: uint32, i: Uint64 } = struct { _uint32: uint32, i: atomic::Uint64 } {}
    {
        let o = reflect::type_of(&unsigned).elem().field(1).offset
        if o != 8 {
            t.fatalf("Uint64 offset = %d, want 8", o)
        }
    }
    {
        let p = reflect::value_of(&unsigned).elem().field(1).addr().pointer()
        if p & 7 != 0 {
            t.fatalf("Int64 pointer = %#x, want 8-aligned", p)
        }
    }
}

//go:linkname test_nil_deref sync/atomic.TestNilDeref
export function test_nil_deref(t: &testing::T) {
    let funcs = ([() -> unit; 58]) { function() {
        compare_and_swap_int32(nil, 0, 0)
    }, function() {
        (nil as &Int32).compare_and_swap(0, 0)
    }, function() {
        compare_and_swap_int64(nil, 0, 0)
    }, function() {
        (nil as &Int64).compare_and_swap(0, 0)
    }, function() {
        compare_and_swap_uint32(nil, 0, 0)
    }, function() {
        (nil as &Uint32).compare_and_swap(0, 0)
    }, function() {
        compare_and_swap_uint64(nil, 0, 0)
    }, function() {
        (nil as &Uint64).compare_and_swap(0, 0)
    }, function() {
        compare_and_swap_uintptr(nil, 0, 0)
    }, function() {
        (nil as &Uintptr).compare_and_swap(0, 0)
    }, function() {
        compare_and_swap_pointer(nil, nil, nil)
    }, function() {
        (nil as &Pointer<byte>).compare_and_swap(nil, nil)
    }, function() {
        swap_int32(nil, 0)
    }, function() {
        (nil as &Int32).swap(0)
    }, function() {
        swap_uint32(nil, 0)
    }, function() {
        (nil as &Uint32).swap(0)
    }, function() {
        swap_int64(nil, 0)
    }, function() {
        (nil as &Int64).swap(0)
    }, function() {
        swap_uint64(nil, 0)
    }, function() {
        (nil as &Uint64).swap(0)
    }, function() {
        swap_uintptr(nil, 0)
    }, function() {
        (nil as &Uintptr).swap(0)
    }, function() {
        swap_pointer(nil, nil)
    }, function() {
        (nil as &Pointer<byte>).swap(nil)
    }, function() {
        add_int32(nil, 0)
    }, function() {
        (nil as &Int32).add(0)
    }, function() {
        add_uint32(nil, 0)
    }, function() {
        (nil as &Uint32).add(0)
    }, function() {
        add_int64(nil, 0)
    }, function() {
        (nil as &Int64).add(0)
    }, function() {
        add_uint64(nil, 0)
    }, function() {
        (nil as &Uint64).add(0)
    }, function() {
        add_uintptr(nil, 0)
    }, function() {
        (nil as &Uintptr).add(0)
    }, function() {
        load_int32(nil)
    }, function() {
        (nil as &Int32).load()
    }, function() {
        load_int64(nil)
    }, function() {
        (nil as &Int64).load()
    }, function() {
        load_uint32(nil)
    }, function() {
        (nil as &Uint32).load()
    }, function() {
        load_uint64(nil)
    }, function() {
        (nil as &Uint64).load()
    }, function() {
        load_uintptr(nil)
    }, function() {
        (nil as &Uintptr).load()
    }, function() {
        load_pointer(nil)
    }, function() {
        (nil as &Pointer<byte>).load()
    }, function() {
        store_int32(nil, 0)
    }, function() {
        (nil as &Int32).store(0)
    }, function() {
        store_int64(nil, 0)
    }, function() {
        (nil as &Int64).store(0)
    }, function() {
        store_uint32(nil, 0)
    }, function() {
        (nil as &Uint32).store(0)
    }, function() {
        store_uint64(nil, 0)
    }, function() {
        (nil as &Uint64).store(0)
    }, function() {
        store_uintptr(nil, 0)
    }, function() {
        (nil as &Uintptr).store(0)
    }, function() {
        store_pointer(nil, nil)
    }, function() {
        (nil as &Pointer<byte>).store(nil)
    } }
    for f in funcs {
        function() {
            defer function() {
                runtime::gc()
                recover()
            }()
            f()
        }()
    }
}

// Test that this compiles.
// When atomic.Pointer used _ [0]T, it did not.
export struct List {
    export next: Pointer<List>,
}
