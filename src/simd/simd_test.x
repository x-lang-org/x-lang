// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd

// Translated from go1.27.5 src/simd/simd_test.go
module simd_test

import simd
import slices
import testing
import unsafe as _

interface Signed = integer | int8 | int16 | int32 | int64

interface Unsigned = uint | uint8 | uint16 | uint32 | uint64 | uintptr

interface IntegerValue = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr

interface FloatValue = float32 | float

interface Number = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float

//go:linkname test_int8s simd.TestInt8s
export function test_int8s(mutable t: &testing::T) {
    let in1: [int8] = [
        1, -2, 3, -4, 5, -6, 7, -8, 9, -10, 11, -12, 13, -14, 15, -16, 17, -18, 19, -20, 21, -22,
        23, -24, 25, -26, 27, -28, 29, -30, 31, -32, 33, -34, 35, -36, 37, -38, 39, -40, 41, -42,
        43, -44, 45, -46, 47, -48, 49, -50, 51, -52, 53, -54, 55, -56, 57, -58, 59, -60, 61, -62,
        63, -64
    ]
    let mutable in2 = ([int8])::with_length(64)
    for i in 0..<in2.length() {
        in2[i] = 2
    }
    let x = simd::load_int8s(in1)
    let y = simd::load_int8s(in2)
    if x.len() <= 0 {
        t.errorf("Int8s.Len() returned <= 0")
    }
    let sum = x.add(y)
    let diff = x.sub(y)
    let neg = x.neg()
    let abs = x.abs()
    let buf = ([int8])::with_length(x.len())
    sum.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] + in2[i]
            if buf[i] != expected {
                t.errorf("Add at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    diff.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] - in2[i]
            if buf[i] != expected {
                t.errorf("Sub at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    neg.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = -in1[i]
            if buf[i] != expected {
                t.errorf("Neg at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    abs.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let mutable expected = in1[i]
            if expected < 0 {
                expected = -expected
            }
            if buf[i] != expected {
                t.errorf("Abs at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_int16s simd.TestInt16s
export function test_int16s(mutable t: &testing::T) {
    let mutable in1 = ([int16])::with_length(32)
    let mutable in2 = ([int16])::with_length(32)
    for i in 0..<in1.length() {
        in1[i] = ((i + 1) * 100) as int16
        if i % 2 != 0 {
            in1[i] = -in1[i]
        }
        in2[i] = 10
    }
    let x = simd::load_int16s(in1)
    let y = simd::load_int16s(in2)
    let sum = x.add(y)
    let buf = ([int16])::with_length(x.len())
    sum.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] + in2[i]
            if buf[i] != expected {
                t.errorf("Int16s Add at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_left = x.rotate_all_left(3)
    rot_left.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i] as uint16
            let expected = ((val << 3) | (val >> 13)) as int16
            if buf[i] != expected {
                t.errorf("Int16s RotateAllLeft at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_right = x.rotate_all_right(19)
    rot_right.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i] as uint16
            let expected = ((val >> 3) | (val << 13)) as int16
            if buf[i] != expected {
                t.errorf("Int16s RotateAllRight(19) at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_int32s simd.TestInt32s
export function test_int32s(mutable t: &testing::T) {
    let mutable in1 = ([int32])::with_length(16)
    let mutable in2 = ([int32])::with_length(16)
    for i in 0..<in1.length() {
        in1[i] = ((i + 1) * 1000) as int32
        if i % 2 != 0 {
            in1[i] = -in1[i]
        }
        in2[i] = 100
    }
    let x = simd::load_int32s(in1)
    let y = simd::load_int32s(in2)
    let sum = x.add(y)
    let buf = ([int32])::with_length(x.len())
    sum.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] + in2[i]
            if buf[i] != expected {
                t.errorf("Int32s Add at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_left = x.rotate_all_left(5)
    rot_left.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i] as uint32
            let expected = ((val << 5) | (val >> 27)) as int32
            if buf[i] != expected {
                t.errorf("Int32s RotateAllLeft at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_right = x.rotate_all_right(37)
    rot_right.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i] as uint32
            let expected = ((val >> 5) | (val << 27)) as int32
            if buf[i] != expected {
                t.errorf("Int32s RotateAllRight(37) at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_int64s simd.TestInt64s
export function test_int64s(mutable t: &testing::T) {
    let mutable in1 = ([int64])::with_length(8)
    let mutable in2 = ([int64])::with_length(8)
    for i in 0..<in1.length() {
        in1[i] = ((i + 1) * 10000) as int64
        if i % 2 != 0 {
            in1[i] = -in1[i]
        }
        in2[i] = 1000
    }
    let x = simd::load_int64s(in1)
    let y = simd::load_int64s(in2)
    let sum = x.add(y)
    let buf = ([int64])::with_length(x.len())
    sum.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] + in2[i]
            if buf[i] != expected {
                t.errorf("Int64s Add at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_left = x.rotate_all_left(7)
    rot_left.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i] as uint64
            let expected = ((val << 7) | (val >> 57)) as int64
            if buf[i] != expected {
                t.errorf("Int64s RotateAllLeft at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_right = x.rotate_all_right(71)
    rot_right.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i] as uint64
            let expected = ((val >> 7) | (val << 57)) as int64
            if buf[i] != expected {
                t.errorf("Int64s RotateAllRight(71) at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_uint8s simd.TestUint8s
export function test_uint8s(mutable t: &testing::T) {
    let mutable in1 = ([uint8])::with_length(64)
    let mutable in2 = ([uint8])::with_length(64)
    for i in 0..<in1.length() {
        in1[i] = (i + 1) as uint8
        in2[i] = 10
    }
    let x = simd::load_uint8s(in1)
    let y = simd::load_uint8s(in2)
    let avg = x.average(y)
    let buf = ([uint8])::with_length(x.len())
    avg.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = (((in1[i] as integer) + (in2[i] as integer) + 1) >> 1) as uint8
            if buf[i] != expected {
                t.errorf("Uint8s Average at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_float32s simd.TestFloat32s
export function test_float32s(mutable t: &testing::T) {
    let mutable in1 = ([float32])::with_length(16)
    let mutable in2 = ([float32])::with_length(16)
    for i in 0..<in1.length() {
        let mutable val = (i as float32) + 1.5
        if i % 2 != 0 {
            val = -val
        }
        in1[i] = val
        in2[i] = 0.5
    }
    let x = simd::load_float32s(in1)
    let y = simd::load_float32s(in2)
    let sum = x.add(y)
    let buf = ([float32])::with_length(x.len())
    sum.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] + in2[i]
            if buf[i] != expected {
                t.errorf("Float32s Add at %d: got %f, want %f", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_float64s simd.TestFloat64s
export function test_float64s(mutable t: &testing::T) {
    let mutable in1 = ([float])::with_length(8)
    let mutable in2 = ([float])::with_length(8)
    for i in 0..<in1.length() {
        let mutable val = (i as float) * 10.0 + 10.25
        if i % 2 != 0 {
            val = -val
        }
        in1[i] = val
        in2[i] = 1.0
    }
    let x = simd::load_float64s(in1)
    let y = simd::load_float64s(in2)
    let mul = x.mul(y)
    let buf = ([float])::with_length(x.len())
    mul.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let expected = in1[i] * in2[i]
            if buf[i] != expected {
                t.errorf("Float64s Mul at %d: got %f, want %f", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_uint16s simd.TestUint16s
export function test_uint16s(mutable t: &testing::T) {
    let mutable in1 = ([uint16])::with_length(32)
    for i in 0..<in1.length() {
        in1[i] = ((i + 1) * 100) as uint16
    }
    let x = simd::load_uint16s(in1)
    let buf = ([uint16])::with_length(x.len())
    let rot_left = x.rotate_all_left(3)
    rot_left.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i]
            let expected = (val << 3) | (val >> 13)
            if buf[i] != expected {
                t.errorf("Uint16s RotateAllLeft at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_right = x.rotate_all_right(19)
    rot_right.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i]
            let expected = (val >> 3) | (val << 13)
            if buf[i] != expected {
                t.errorf("Uint16s RotateAllRight(19) at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_uint32s simd.TestUint32s
export function test_uint32s(mutable t: &testing::T) {
    let mutable in1 = ([uint32])::with_length(16)
    for i in 0..<in1.length() {
        in1[i] = ((i + 1) * 1000) as uint32
    }
    let x = simd::load_uint32s(in1)
    let buf = ([uint32])::with_length(x.len())
    let rot_left = x.rotate_all_left(5)
    rot_left.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i]
            let expected = (val << 5) | (val >> 27)
            if buf[i] != expected {
                t.errorf("Uint32s RotateAllLeft at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_right = x.rotate_all_right(37)
    rot_right.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i]
            let expected = (val >> 5) | (val << 27)
            if buf[i] != expected {
                t.errorf("Uint32s RotateAllRight(37) at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

//go:linkname test_uint64s simd.TestUint64s
export function test_uint64s(mutable t: &testing::T) {
    let mutable in1 = ([uint64])::with_length(8)
    for i in 0..<in1.length() {
        in1[i] = ((i + 1) * 10000) as uint64
    }
    let x = simd::load_uint64s(in1)
    let buf = ([uint64])::with_length(x.len())
    let rot_left = x.rotate_all_left(7)
    rot_left.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i]
            let expected = (val << 7) | (val >> 57)
            if buf[i] != expected {
                t.errorf("Uint64s RotateAllLeft at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
    let rot_right = x.rotate_all_right(71)
    rot_right.store(buf)
    {
        let mutable i = 0
        while i < x.len() and i < in1.length() {
            let val = in1[i]
            let expected = (val >> 7) | (val << 57)
            if buf[i] != expected {
                t.errorf("Uint64s RotateAllRight(71) at %d: got %d, want %d", i, buf[i], expected)
            }
            i += 1
        }
    }
}

export interface HasStoreLen<E: Number> {
    function store(s: [E])
    function len() -> integer
}

function test_broadcast_inner<E: Number, V: HasStoreLen<E>>(mutable t: &testing::T, x: E, f: (E) -> V) {
    let v = f(x)
    let s = ([E])::with_length(v.len())
    v.store(s)
    for e in s {
        if e != x {
            t.errorf("Expected %v, saw %v", x, e)
        }
    }
}

//go:linkname test_broadcast simd.TestBroadcast
export function test_broadcast(t: &testing::T) {
    test_broadcast_inner(t, (-2) as int8, simd::broadcast_int8s)
    test_broadcast_inner(t, (-2) as int16, simd::broadcast_int16s)
    test_broadcast_inner(t, (-2) as int32, simd::broadcast_int32s)
    test_broadcast_inner(t, (-2) as int64, simd::broadcast_int64s)
    test_broadcast_inner(t, 99 as uint8, simd::broadcast_uint8s)
    test_broadcast_inner(t, 9999 as uint16, simd::broadcast_uint16s)
    test_broadcast_inner(t, 99991111 as uint32, simd::broadcast_uint32s)
    test_broadcast_inner(t, 112233445599887766 as uint64, simd::broadcast_uint64s)
    test_broadcast_inner(t, 99991111 as float32, simd::broadcast_float32s)
    test_broadcast_inner(t, 112233445599887766 as float, simd::broadcast_float64s)
}

//go:linkname test_mask_to_int simd.TestMaskToInt
export function test_mask_to_int(mutable t: &testing::T) {
    let top_bits = simd::broadcast_uint8s(0x80)
    let got = ([int8])::with_length(top_bits.len())
    top_bits.equal(top_bits).to_int8s().store(got)
    let want = slices::repeat([-1], top_bits.len())
    if not slices::equal(want, got) {
        t.errorf("Wanted %v, got %v", want, got)
    }
}

//go:noinline
function four() -> uint64 {
    return 4
}

//go:linkname test_shift_all_left simd.TestShiftAllLeft
export function test_shift_all_left(mutable t: &testing::T) {
    let in: [int16] = [
        1, 2, 4, 8, 16, 32, 64, 128, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0
    ]
    let v = simd::load_int16s(in)
    let want = [
        1 << 4, 2 << 4, 4 << 4, 8 << 4, 16 << 4, 32 << 4, 64 << 4, 128 << 4, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    ][..<v.len()]
    {
        let res = v.shift_all_left(4)
        let got = ([int16])::with_length(res.len())
        res.store(got)
        if not slices::equal(want, got) {
            t.errorf("Wanted %v, got %v", want, got)
        }
    }
    {
        let res = v.shift_all_left(four())
        let got = ([int16])::with_length(res.len())
        res.store(got)
        if not slices::equal(want, got) {
            t.errorf("Wanted %v, got %v", want, got)
        }
    }
}
