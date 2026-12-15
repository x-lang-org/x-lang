// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import runtime
import testing
import unsafe

// global pointer slot
let mutable a: &[uint; 8]

// unfoldable true
let always = true

// Test to make sure that a pointer value which is alive
// across a call is retained, even when there are matching
// conversions to/from uintptr around the call.
// We arrange things very carefully to have to/from
// conversions on either side of the call which cannot be
// combined with any other conversions.
function f_ssa() -> &[uint; 8] {
    let mutable x: uintptr = 0
    if always {
        x = ((a as unsafe::Pointer) as uintptr)
    } else {
        x = 0
    }
    a = nil
    let mutable p = (x as unsafe::Pointer)
    runtime::gc()
    let mutable y = (p as uintptr)
    let mutable z: uintptr = 0
    if always {
        z = y
    } else {
        z = 0
    }
    return ((z as unsafe::Pointer) as (&[uint; 8]))
}

// g_ssa is the same as f_ssa, but with a bit of pointer
// arithmetic for added insanity.
function g_ssa() -> &[uint; 7] {
    let mutable x: uintptr = 0
    if always {
        x = ((a as unsafe::Pointer) as uintptr)
    } else {
        x = 0
    }
    a = nil
    x += unsafe::sizeof((0 as integer))
    let mutable p = (x as unsafe::Pointer)
    runtime::gc()
    let mutable y = (p as uintptr)
    let mutable z: uintptr = 0
    if always {
        z = y
    } else {
        z = 0
    }
    return ((z as unsafe::Pointer) as (&[uint; 7]))
}

function testf(mutable t: &testing::T) {
    a = new([uint; 8])
    {
        let mutable i = 0
        while i < 8 {
            a[i] = 0xabcd
            i += 1
        }
    }
    let mutable c = f_ssa()
    {
        let mutable i_1 = 0
        while i_1 < 8 {
            if c[i_1] != 0xabcd {
                t.fatalf("%d:%x\n", i_1, c[i_1])
            }
            i_1 += 1
        }
    }
}

function testg(mutable t: &testing::T) {
    a = new([uint; 8])
    {
        let mutable i = 0
        while i < 8 {
            a[i] = 0xabcd
            i += 1
        }
    }
    let mutable c = g_ssa()
    {
        let mutable i_1 = 0
        while i_1 < 7 {
            if c[i_1] != 0xabcd {
                t.fatalf("%d:%x\n", i_1, c[i_1])
            }
            i_1 += 1
        }
    }
}

function alias_ssa(mutable ui64: &uint64, mutable ui32: &uint32) -> uint32 {
    *ui32 = 0xffffffff
    *ui64 = 0
    let mutable ret = *ui32
    *ui64 = 0xffffffffffffffff
    return ret
}

function testdse(mutable t: &testing::T) {
    let mutable x = ((-1) as int64)
    let mutable ui64 = (((&x) as unsafe::Pointer) as (&uint64))
    let mutable ui32 = (((&x) as unsafe::Pointer) as (&uint32))
    {
        let (mutable want, mutable got) = ((0 as uint32), alias_ssa(ui64, ui32))
        if got != want {
            t.fatalf("alias_ssa: wanted %d, got %d\n", want, got)
        }
    }
}

export function test_unsafe(mutable t: &testing::T) {
    testf(t)
    testg(t)
    testdse(t)
}
