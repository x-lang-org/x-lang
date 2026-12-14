// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/simd_test.go
module simd_test

import reflect
import simd.archsimd
import testing

let mutable sink: any = nil

export function test_type(t: &testing::T) {
    // Testing:
    // - Defined as another struct's field is ok
    // - Pointer is ok
    // - Type definition is ok
    // - Type alias is ok
    // - Type conversion is ok
    // - Conversion to interface is ok
    alias Alias = archsimd::Int32x4
    type VecT = archsimd::Int32x4
    struct MyStruct {
        x: Alias,
        y: &archsimd::Int32x4,
        z: VecT,
    }
    let mutable vals: [int32; 4] = [1, 2, 3, 4]
    let mutable v = MyStruct { x: archsimd::load_int32x4_array(&vals) }
    let want: [int32] = [12, 24, 36, 48]
    let mutable y = archsimd::load_int32x4_array(&vals)
    v.y = &y
    sink = y
    v.z = archsimd::load_int32x4_array(&[10, 20, 30, 40]) as VecT
    *v.y = v.y.add(v.x).add(archsimd::int32x4(v.z))
    let mutable got = ([int32; 4])::zero()
    v.y.store_array(&got)
    check_slices(t, got[..], want)
}

export function test_uncomparable(t: &testing::T) {
    let x: any = archsimd::load_uint32x4_array(&[1, 2, 3, 4])
    let y: any = archsimd::load_uint32x4_array(&[5, 6, 7, 8])
    let should_panic = function(fn: () -> unit) {
        defer function() {
            if recover() == nil {
                panic("did not panic")
            }
        }()
        fn()
    }
    should_panic(function() {
        _ = x == y
    })
}

export function test_func_value(t: &testing::T) {
    let mutable xv: [int32; 4] = [1, 2, 3, 4]
    let mutable yv: [int32; 4] = [5, 6, 7, 8]
    let want: [int32] = [6, 8, 10, 12]
    let mutable x = archsimd::load_int32x4_array(&xv)
    let y = archsimd::load_int32x4_array(&yv)
    let fn = archsimd::int32x4.add
    sink = fn
    x = fn(x, y)
    let mutable got = ([int32; 4])::zero()
    x.store_array(&got)
    check_slices(t, got[..], want)
}

export function test_reflect_method(mutable t: &testing::T) {
    let mutable xv: [int32; 4] = [1, 2, 3, 4]
    let mutable yv: [int32; 4] = [5, 6, 7, 8]
    let want: [int32] = [6, 8, 10, 12]
    let mutable x = archsimd::load_int32x4_array(&xv)
    let y = archsimd::load_int32x4_array(&yv)
    let (m, ok) = reflect::type_of(x).method_by_name("Add")
    if not ok {
        t.common.fatal("Add method not found")
    }
    let fn = assert_as<(archsimd::Int32x4, archsimd::Int32x4) -> archsimd::Int32x4>(m.func.interface())
    x = fn(x, y)
    let mutable got = ([int32; 4])::zero()
    x.store_array(&got)
    check_slices(t, got[..], want)
}

export function test_vector_conversion(mutable t: &testing::T) {
    let mutable xv: [int32; 4] = [1, 2, 3, 4]
    let x = archsimd::load_int32x4_array(&xv)
    let x_promoted = x.to_bits().reshape_to_uint64s().bits_to_int64()
    let x_promoted_demoted = x_promoted.to_bits().reshape_to_uint32s().bits_to_int32()
    let mutable got = ([int32; 4])::zero()
    x_promoted_demoted.store_array(&got)
    for i in 0..<4 {
        if xv[i] != got[i] {
            t.common.errorf("Result at %d incorrect: want %d, got %d", i, xv[i], got[i])
        }
    }
}

export function test_mask_conversion(t: &testing::T) {
    let x = archsimd::load_int32x4([5, 0, 7, 0])
    let mask = archsimd::Int32x4 {}.sub(x).to_mask()
    let y = archsimd::load_int32x4([1, 2, 3, 4]).add(x).masked(mask)
    let want: [int32; 4] = [6, 0, 10, 0]
    let got = ([int32])::with_length(4)
    y.store(got)
    check_slices(t, got[..], want[..])
}

export function test_broadcast_uint32x4(t: &testing::T) {
    let s = ([uint32])::with_length_and_capacity(4, 4)
    archsimd::broadcast_uint32x4(123456789).store(s)
    check_slices(t, s, [123456789, 123456789, 123456789, 123456789])
}

export function test_broadcast_float32x4(t: &testing::T) {
    let s = ([float32])::with_length_and_capacity(4, 4)
    archsimd::broadcast_float32x4(3.14).store(s)
    check_slices(t, s, [3.14, 3.14, 3.14, 3.14])
}

export function test_broadcast_float64x2(t: &testing::T) {
    let s = ([float])::with_length_and_capacity(2, 2)
    archsimd::broadcast_float64x2(3.14).store(s)
    check_slices(t, s, [3.14, 3.14])
}

export function test_broadcast_uint64x2(t: &testing::T) {
    let s = ([uint64])::with_length_and_capacity(2, 2)
    archsimd::broadcast_uint64x2(123456789012345).store(s)
    check_slices(t, s, [123456789012345, 123456789012345])
}

export function test_broadcast_uint16x8(t: &testing::T) {
    let s = ([uint16])::with_length_and_capacity(8, 8)
    archsimd::broadcast_uint16x8(12345).store(s)
    check_slices(t, s, [12345, 12345, 12345, 12345, 12345, 12345, 12345, 12345])
}

export function test_broadcast_int8x16(t: &testing::T) {
    let s = ([int8])::with_length_and_capacity(16, 16)
    archsimd::broadcast_int8x16(-123).store(s)
    check_slices(t, s, [-123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123, -123])
}

export function test_broadcast_uint8x16(t: &testing::T) {
    let s = ([uint8])::with_length_and_capacity(16, 16)
    archsimd::broadcast_uint8x16(200).store(s)
    check_slices(t, s, [200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200, 200])
}

export function test_broadcast_int16x8(t: &testing::T) {
    let s = ([int16])::with_length_and_capacity(8, 8)
    archsimd::broadcast_int16x8(-12345).store(s)
    check_slices(t, s, [-12345, -12345, -12345, -12345, -12345, -12345, -12345, -12345])
}

export function test_broadcast_int32x4(t: &testing::T) {
    let s = ([int32])::with_length_and_capacity(4, 4)
    archsimd::broadcast_int32x4(-123456789).store(s)
    check_slices(t, s, [-123456789, -123456789, -123456789, -123456789])
}

export function test_broadcast_int64x2(t: &testing::T) {
    let s = ([int64])::with_length_and_capacity(2, 2)
    archsimd::broadcast_int64x2(-123456789).store(s)
    check_slices(t, s, [-123456789, -123456789])
}

export function test_string(mutable t: &testing::T) {
    let x = archsimd::load_uint32x4([0, 1, 2, 3])
    let y = archsimd::load_int64x2([-44, -5])
    let z = archsimd::load_float32x4([0.5, 1.5, -2.5, 3.5e9])
    let w = archsimd::load_float64x2([-2.5, 3.5e9])
    let sx = "{0,1,2,3}"
    let sy = "{-44,-5}"
    let sz = "{0.5,1.5,-2.5,3.5e+09}"
    let sw = "{-2.5,3.5e+09}"
    if x.string() != sx {
        t.common.errorf("x=%s wanted %s", x, sx)
    }
    if y.string() != sy {
        t.common.errorf("y=%s wanted %s", y, sy)
    }
    if z.string() != sz {
        t.common.errorf("z=%s wanted %s", z, sz)
    }
    if w.string() != sw {
        t.common.errorf("w=%s wanted %s", w, sw)
    }
    t.common.logf("w=%s", w)
    t.common.logf("x=%s", x)
    t.common.logf("y=%s", y)
    t.common.logf("z=%s", z)
}

function stringy<T: interface { function string() -> string }>(v: T) -> string {
    return v.string()
}

function double<T: interface { function add(_: T) -> T }>(v: T) -> T {
    return v.add(v)
}

// Test that vector type instantiation works correctly, see issue #77444.
export function test_type_param(mutable t: &testing::T) {
    let x = archsimd::load_int64x2([1, 1])
    let y = archsimd::load_int64x2([1, 1])
    {
        let got = stringy(x)
        if got != y.string() {
            t.common.fatalf("string(x) = %q, want %q", got, y.string())
        }
    }
    let mutable want: [int64; 2] = ([int64; 2])::zero()
    let mutable got: [int64; 2] = ([int64; 2])::zero()
    y.add(y).store_array(&want)
    double(x).store_array(&got)
    if got != want {
        t.common.fatalf("double(x) = %v, want %v", got, want)
    }
}

export function test_many_floats(t: &testing::T) {
    test_many_floats_inner(1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31, 32)
}

let mutable float64_sink: float = 0.0

//go:noinline
function test_many_floats_inner(a1: float, a2: float, a3: float, a4: float, a5: float, a6: float, a7: float, a8: float, a9: float, a10: float, a11: float, a12: float, a13: float, a14: float, a15: float, a16: float, a17: float, a18: float, a19: float, a20: float, a21: float, a22: float, a23: float, a24: float, a25: float, a26: float, a27: float, a28: float, a29: float, a30: float, a31: float, a32: float) {
    float64_sink += a1
    float64_sink *= a2
    float64_sink -= a3
    float64_sink /= a4
    float64_sink += a5
    float64_sink *= a6
    float64_sink -= a7
    float64_sink /= a8
    float64_sink += a9
    float64_sink *= a10
    float64_sink -= a11
    float64_sink /= a12
    float64_sink += a13
    float64_sink *= a14
    float64_sink -= a15
    float64_sink /= a16
    float64_sink += a17
    float64_sink *= a18
    float64_sink -= a19
    float64_sink /= a20
    float64_sink += a21
    float64_sink *= a22
    float64_sink -= a23
    float64_sink /= a24
    float64_sink += a25
    float64_sink *= a26
    float64_sink -= a27
    float64_sink /= a28
    float64_sink += a29
    float64_sink *= a30
    float64_sink -= a31
    float64_sink /= a32
}

export function test_slices_int8_set_elem(t: &testing::T) {
    let mutable a: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let mutable v = archsimd::load_int8x16(a)
    v = v.set_elem(3, 13)
    a[3] = 13
    let b = ([int8])::with_length_and_capacity(16, 16)
    v.store(b)
    check_slices(t, a, b)
}

export function test_slices_int8_get_elem(mutable t: &testing::T) {
    let a: [int8] = [
        1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25,
        26, 27, 28, 29, 30, 31, 32
    ]
    let v = archsimd::load_int8x16(a)
    let e = v.get_elem(2)
    if e != a[2] {
        t.common.errorf("GetElem(2) = %d != a[2] = %d", e, a[2])
    }
}

let seventeen = 17 as uint8

export function test_slices_int8_get_elem16(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw EXPECTED panic %v", r)
            } else {
                t.common.errorf("Did not see expected panic")
            }
        }
    }()
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let v = archsimd::load_int8x16(a)
    let e = v.get_elem(seventeen - 1)
    t.common.errorf("Should have panicked, e=%v", e)
}

export function test_slices_int8_get_elem16const(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw EXPECTED panic %v", r)
            } else {
                t.common.errorf("Did not see expected panic")
            }
        }
    }()
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let v = archsimd::load_int8x16(a)
    let e = v.get_elem(16)
    t.common.errorf("Should have panicked, e=%v", e)
}

export function test_slices_int8_get_elem15(mutable t: &testing::T) {
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let v = archsimd::load_int8x16(a)
    let e = v.get_elem(seventeen - 2)
    if e != a[15] {
        t.common.errorf("GetElem(15) = %d != a[15] = %d", e, a[15])
    }
}

export function test_slices_int8_get_elem15const(mutable t: &testing::T) {
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let v = archsimd::load_int8x16(a)
    let e = v.get_elem(15)
    if e != a[15] {
        t.common.errorf("GetElem(15) = %d != a[15] = %d", e, a[15])
    }
}

export function test_slices_int8_set_elem17(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw EXPECTED panic %v", r)
            } else {
                t.common.errorf("Did not see expected panic")
            }
        }
    }()
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let v = archsimd::load_int8x16(a)
    let e = v.set_elem(seventeen, 18).get_elem(2)
    t.common.errorf("Should have panicked, e=%v", e)
}

export function test_slices_int8_set_elem17const(mutable t: &testing::T) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                t.common.logf("Saw EXPECTED panic %v", r)
            } else {
                t.common.errorf("Did not see expected panic")
            }
        }
    }()
    let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
    let v = archsimd::load_int8x16(a)
    let e = v.set_elem(17, 18).get_elem(2)
    t.common.errorf("Should have panicked, e=%v", e)
}
