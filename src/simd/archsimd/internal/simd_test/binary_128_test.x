// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/archsimd/internal/simd_test/binary_128_test.go
module simd_test

import runtime
import simd.archsimd
import testing

export function test_add(t: &testing::T) {
    test_float32x4_binary(t, archsimd::Float32x4::add, add_slice<float32>)
    test_float64x2_binary(t, archsimd::Float64x2::add, add_slice<float>)
    test_int16x8_binary(t, archsimd::Int16x8::add, add_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::add, add_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::add, add_slice<int64>)
    test_int8x16_binary(t, archsimd::Int8x16::add, add_slice<int8>)
    test_uint32x4_binary(t, archsimd::Uint32x4::add, add_slice<uint32>)
    test_uint64x2_binary(t, archsimd::Uint64x2::add, add_slice<uint64>)
    test_uint16x8_binary(t, archsimd::Uint16x8::add, add_slice<uint16>)
    test_uint8x16_binary(t, archsimd::Uint8x16::add, add_slice<uint8>)
}

export function test_sub(t: &testing::T) {
    test_float32x4_binary(t, archsimd::Float32x4::sub, sub_slice<float32>)
    test_float64x2_binary(t, archsimd::Float64x2::sub, sub_slice<float>)
    test_int32x4_binary(t, archsimd::Int32x4::sub, sub_slice<int32>)
    test_int16x8_binary(t, archsimd::Int16x8::sub, sub_slice<int16>)
    test_int64x2_binary(t, archsimd::Int64x2::sub, sub_slice<int64>)
    test_int8x16_binary(t, archsimd::Int8x16::sub, sub_slice<int8>)
    test_uint32x4_binary(t, archsimd::Uint32x4::sub, sub_slice<uint32>)
    test_uint16x8_binary(t, archsimd::Uint16x8::sub, sub_slice<uint16>)
    test_uint64x2_binary(t, archsimd::Uint64x2::sub, sub_slice<uint64>)
    test_uint8x16_binary(t, archsimd::Uint8x16::sub, sub_slice<uint8>)
}

export function test_max(t: &testing::T) {
    if runtime::GOARCH != "amd64" {
        test_float32x4_binary(t, archsimd::Float32x4::max, max_slice<float32>)
        test_float64x2_binary(t, archsimd::Float64x2::max, max_slice<float>)
    }
    test_int8x16_binary(t, archsimd::Int8x16::max, max_slice<int8>)
    test_int16x8_binary(t, archsimd::Int16x8::max, max_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::max, max_slice<int32>)
    test_uint8x16_binary(t, archsimd::Uint8x16::max, max_slice<uint8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::max, max_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::max, max_slice<uint32>)
}

export function test_min(t: &testing::T) {
    if runtime::GOARCH != "amd64" {
        test_float32x4_binary(t, archsimd::Float32x4::min, min_slice<float32>)
        test_float64x2_binary(t, archsimd::Float64x2::min, min_slice<float>)
    }
    test_int8x16_binary(t, archsimd::Int8x16::min, min_slice<int8>)
    test_int16x8_binary(t, archsimd::Int16x8::min, min_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::min, min_slice<int32>)
    test_uint8x16_binary(t, archsimd::Uint8x16::min, min_slice<uint8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::min, min_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::min, min_slice<uint32>)
}

export function test_and(t: &testing::T) {
    test_int16x8_binary(t, archsimd::Int16x8::and, and_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::and, and_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::and, and_slice<int64>)
    test_int8x16_binary(t, archsimd::Int8x16::and, and_slice<int8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::and, and_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::and, and_slice<uint32>)
    test_uint64x2_binary(t, archsimd::Uint64x2::and, and_slice<uint64>)
    test_uint8x16_binary(t, archsimd::Uint8x16::and, and_slice<uint8>)
}

export function test_and_not(t: &testing::T) {
    test_int16x8_binary(t, archsimd::Int16x8::and_not, and_not_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::and_not, and_not_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::and_not, and_not_slice<int64>)
    test_int8x16_binary(t, archsimd::Int8x16::and_not, and_not_slice<int8>)
    test_uint8x16_binary(t, archsimd::Uint8x16::and_not, and_not_slice<uint8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::and_not, and_not_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::and_not, and_not_slice<uint32>)
    test_uint64x2_binary(t, archsimd::Uint64x2::and_not, and_not_slice<uint64>)
}

export function test_xor(t: &testing::T) {
    test_int16x8_binary(t, archsimd::Int16x8::xor, xor_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::xor, xor_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::xor, xor_slice<int64>)
    test_int8x16_binary(t, archsimd::Int8x16::xor, xor_slice<int8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::xor, xor_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::xor, xor_slice<uint32>)
    test_uint64x2_binary(t, archsimd::Uint64x2::xor, xor_slice<uint64>)
    test_uint8x16_binary(t, archsimd::Uint8x16::xor, xor_slice<uint8>)
}

export function test_or(t: &testing::T) {
    test_int16x8_binary(t, archsimd::Int16x8::or, or_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::or, or_slice<int32>)
    test_int64x2_binary(t, archsimd::Int64x2::or, or_slice<int64>)
    test_int8x16_binary(t, archsimd::Int8x16::or, or_slice<int8>)
    test_uint16x8_binary(t, archsimd::Uint16x8::or, or_slice<uint16>)
    test_uint32x4_binary(t, archsimd::Uint32x4::or, or_slice<uint32>)
    test_uint64x2_binary(t, archsimd::Uint64x2::or, or_slice<uint64>)
    test_uint8x16_binary(t, archsimd::Uint8x16::or, or_slice<uint8>)
}

export function test_mul(t: &testing::T) {
    test_float32x4_binary(t, archsimd::Float32x4::mul, mul_slice<float32>)
    test_float64x2_binary(t, archsimd::Float64x2::mul, mul_slice<float>)
    test_int8x16_binary(t, archsimd::Int8x16::mul, mul_slice<int8>)
    test_uint8x16_binary(t, archsimd::Uint8x16::mul, mul_slice<uint8>)
    test_int16x8_binary(t, archsimd::Int16x8::mul, mul_slice<int16>)
    test_int32x4_binary(t, archsimd::Int32x4::mul, mul_slice<int32>)
}

export function test_div(t: &testing::T) {
    test_float32x4_binary(t, archsimd::Float32x4::div, div_slice<float32>)
    test_float64x2_binary(t, archsimd::Float64x2::div, div_slice<float>)
}

export function test_get_elem(mutable t: &testing::T) {
    {
        let a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
        let v = archsimd::load_int8x16(a)
        {
            let e = v.get_elem(2)
            if e != a[2] {
                t.errorf("Int8x16.GetElem(2) = %d, want %d", e, a[2])
            }
        }
    }
    {
        let a: [int16] = [10, 20, 30, 40, 50, 60, 70, 80]
        let v = archsimd::load_int16x8(a)
        {
            let e = v.get_elem(3)
            if e != a[3] {
                t.errorf("Int16x8.GetElem(3) = %d, want %d", e, a[3])
            }
        }
    }
    {
        let a: [int32] = [100, 200, 300, 400]
        let v = archsimd::load_int32x4(a)
        {
            let e = v.get_elem(1)
            if e != a[1] {
                t.errorf("Int32x4.GetElem(1) = %d, want %d", e, a[1])
            }
        }
    }
    {
        let a: [int64] = [1000, 2000]
        let v = archsimd::load_int64x2(a)
        {
            let e = v.get_elem(0)
            if e != a[0] {
                t.errorf("Int64x2.GetElem(0) = %d, want %d", e, a[0])
            }
        }
    }
    {
        let a: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
        let v = archsimd::load_uint8x16(a)
        {
            let e = v.get_elem(5)
            if e != a[5] {
                t.errorf("Uint8x16.GetElem(5) = %d, want %d", e, a[5])
            }
        }
    }
    {
        let a: [uint16] = [100, 200, 300, 400, 500, 600, 700, 800]
        let v = archsimd::load_uint16x8(a)
        {
            let e = v.get_elem(7)
            if e != a[7] {
                t.errorf("Uint16x8.GetElem(7) = %d, want %d", e, a[7])
            }
        }
    }
    {
        let a: [uint32] = [1000, 2000, 3000, 4000]
        let v = archsimd::load_uint32x4(a)
        {
            let e = v.get_elem(2)
            if e != a[2] {
                t.errorf("Uint32x4.GetElem(2) = %d, want %d", e, a[2])
            }
        }
    }
    {
        let a: [uint64] = [10000, 20000]
        let v = archsimd::load_uint64x2(a)
        {
            let e = v.get_elem(1)
            if e != a[1] {
                t.errorf("Uint64x2.GetElem(1) = %d, want %d", e, a[1])
            }
        }
    }
    {
        let a: [float32] = [1.0, 2.0, 3.0, 4.0]
        let v = archsimd::load_float32x4(a)
        {
            let e = v.get_elem(3)
            if e != a[3] {
                t.errorf("Float32x4.GetElem(3) = %f, want %f", e, a[3])
            }
        }
    }
    {
        let a = [10.5, 20.5]
        let v = archsimd::load_float64x2(a)
        {
            let e = v.get_elem(0)
            if e != a[0] {
                t.errorf("Float64x2.GetElem(0) = %f, want %f", e, a[0])
            }
        }
    }
}

export function test_set_elem(t: &testing::T) {
    {
        let mutable a: [int8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
        let mutable v = archsimd::load_int8x16(a)
        v = v.set_elem(3, 99 as int8)
        a[3] = 99
        let b = ([int8])::with_length(16)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [int16] = [10, 20, 30, 40, 50, 60, 70, 80]
        let mutable v = archsimd::load_int16x8(a)
        v = v.set_elem(5, 123 as int16)
        a[5] = 123
        let b = ([int16])::with_length(8)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [int32] = [100, 200, 300, 400]
        let mutable v = archsimd::load_int32x4(a)
        v = v.set_elem(2, 999 as int32)
        a[2] = 999
        let b = ([int32])::with_length(4)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [int64] = [1000, 2000]
        let mutable v = archsimd::load_int64x2(a)
        v = v.set_elem(1, 5555 as int64)
        a[1] = 5555
        let b = ([int64])::with_length(2)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [uint8] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16]
        let mutable v = archsimd::load_uint8x16(a)
        v = v.set_elem(7, 200 as uint8)
        a[7] = 200
        let b = ([uint8])::with_length(16)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [uint16] = [100, 200, 300, 400, 500, 600, 700, 800]
        let mutable v = archsimd::load_uint16x8(a)
        v = v.set_elem(0, 1111 as uint16)
        a[0] = 1111
        let b = ([uint16])::with_length(8)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [uint32] = [1000, 2000, 3000, 4000]
        let mutable v = archsimd::load_uint32x4(a)
        v = v.set_elem(3, 9999 as uint32)
        a[3] = 9999
        let b = ([uint32])::with_length(4)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [uint64] = [10000, 20000]
        let mutable v = archsimd::load_uint64x2(a)
        v = v.set_elem(0, 55555 as uint64)
        a[0] = 55555
        let b = ([uint64])::with_length(2)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a: [float32] = [1.0, 2.0, 3.0, 4.0]
        let mutable v = archsimd::load_float32x4(a)
        v = v.set_elem(1, 42.5 as float32)
        a[1] = 42.5
        let b = ([float32])::with_length(4)
        v.store(b)
        check_slices(t, b, a)
    }
    {
        let mutable a = [10.5, 20.5]
        let mutable v = archsimd::load_float64x2(a)
        v = v.set_elem(0, 99.9 as float)
        a[0] = 99.9
        let b = ([float])::with_length(2)
        v.store(b)
        check_slices(t, b, a)
    }
}
