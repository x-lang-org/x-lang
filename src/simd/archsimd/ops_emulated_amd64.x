// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/ops_emulated_amd64.go
module archsimd

// Float32x4.abs returns the absolute values of the elements of x
// Emulated, CPU Feature AVX
export function (x: Float32x4).abs() -> Float32x4 {
    let mask = broadcast_uint32x4(0x80000000)
    return x.to_bits().and_not(mask).bits_to_float32()
}

// Float32x8.abs returns the absolute values of the elements of x
// Emulated, CPU Feature AVX2
export function (x: Float32x8).abs() -> Float32x8 {
    let mask = broadcast_uint32x8(0x80000000)
    return x.to_bits().and_not(mask).bits_to_float32()
}

// Float32x16.abs returns the absolute values of the elements of x
// Emulated, CPU Feature AVX512
export function (x: Float32x16).abs() -> Float32x16 {
    let mask = broadcast_uint32x16(0x80000000)
    return x.to_bits().and_not(mask).bits_to_float32()
}

// Float64x2.abs returns the absolute values of the elements of x
// Emulated, CPU Feature AVX
export function (x: Float64x2).abs() -> Float64x2 {
    let mask = broadcast_uint64x2(0x8000000000000000)
    return x.to_bits().and_not(mask).bits_to_float64()
}

// Float64x4.abs returns the absolute values of the elements of x
// Emulated, CPU Feature AVX2
export function (x: Float64x4).abs() -> Float64x4 {
    let mask = broadcast_uint64x4(0x8000000000000000)
    return x.to_bits().and_not(mask).bits_to_float64()
}

// Float64x8.abs returns the absolute values of the elements of x
// Emulated, CPU Feature AVX512
export function (x: Float64x8).abs() -> Float64x8 {
    let mask = broadcast_uint64x8(0x8000000000000000)
    return x.to_bits().and_not(mask).bits_to_float64()
}

// Float32x4.neg returns the negation of the elements of x
// Emulated, CPU Feature AVX
export function (x: Float32x4).neg() -> Float32x4 {
    let mask = broadcast_uint32x4(0x80000000)
    return x.to_bits().xor(mask).bits_to_float32()
}

// Float32x8.neg returns the negation of the elements of x
// Emulated, CPU Feature AVX2
export function (x: Float32x8).neg() -> Float32x8 {
    let mask = broadcast_uint32x8(0x80000000)
    return x.to_bits().xor(mask).bits_to_float32()
}

// Float32x16.neg returns the negation of the elements of x
// Emulated, CPU Feature AVX512
export function (x: Float32x16).neg() -> Float32x16 {
    let mask = broadcast_uint32x16(0x80000000)
    return x.to_bits().xor(mask).bits_to_float32()
}

// Float64x2.neg returns the negation of the elements of x
// Emulated, CPU Feature AVX
export function (x: Float64x2).neg() -> Float64x2 {
    let mask = broadcast_uint64x2(0x8000000000000000)
    return x.to_bits().xor(mask).bits_to_float64()
}

// Float64x4.neg returns the negation of the elements of x
// Emulated, CPU Feature AVX2
export function (x: Float64x4).neg() -> Float64x4 {
    let mask = broadcast_uint64x4(0x8000000000000000)
    return x.to_bits().xor(mask).bits_to_float64()
}

// Float64x8.neg returns the negation of the elements of x
// Emulated, CPU Feature AVX512
export function (x: Float64x8).neg() -> Float64x8 {
    let mask = broadcast_uint64x8(0x8000000000000000)
    return x.to_bits().xor(mask).bits_to_float64()
}

let mutable f0x16 = ([int8; 16]) { -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0 }

let mutable f0x32 = ([int8; 32]) { -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0 }

let mutable f0x64 = ([int8; 64]) { -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0 }

// Int8x16.mul multiplies corresponding elements of two vectors, modulo 2ⁿ.
// Emulated, CPU Feature: AVX
export function (x: Int8x16).mul(y: Int8x16) -> Int8x16 {
    let mask = load_int8x16_array(&f0x16)
    let mask16 = mask.to_bits().reshape_to_uint16s()
    let xe = x.and(mask).to_bits().reshape_to_uint16s()
    let xo = x.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).to_bits().reshape_to_uint16s()
    let yo = y.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s().bits_to_int8()
}

// Uint8x16.mul multiplies corresponding elements of two vectors, modulo 2ⁿ.
// Emulated, CPU Feature: AVX
export function (x: Uint8x16).mul(y: Uint8x16) -> Uint8x16 {
    let mask = load_int8x16_array(&f0x16).to_bits()
    let mask16 = mask.reshape_to_uint16s()
    let xe = x.and(mask).reshape_to_uint16s()
    let xo = x.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).reshape_to_uint16s()
    let yo = y.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s()
}

// Int8x32.mul multiplies corresponding elements of two vectors, modulo 2ⁿ.
// Emulated, CPU Feature: AVX2
export function (x: Int8x32).mul(y: Int8x32) -> Int8x32 {
    let mask = load_int8x32_array(&f0x32)
    let mask16 = mask.to_bits().reshape_to_uint16s()
    let xe = x.and(mask).to_bits().reshape_to_uint16s()
    let xo = x.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).to_bits().reshape_to_uint16s()
    let yo = y.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s().bits_to_int8()
}

// Int8x64.mul multiplies corresponding elements of two vectors, modulo 2ⁿ.
// Emulated, CPU Feature: AVX512
export function (x: Int8x64).mul(y: Int8x64) -> Int8x64 {
    let mask = load_int8x64_array(&f0x64)
    let mask16 = mask.to_bits().reshape_to_uint16s()
    let xe = x.and(mask).to_bits().reshape_to_uint16s()
    let xo = x.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).to_bits().reshape_to_uint16s()
    let yo = y.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s().bits_to_int8()
}

// Uint8x32.mul multiplies corresponding elements of two vectors, modulo 2ⁿ.
// Emulated, CPU Feature: AVX2
export function (x: Uint8x32).mul(y: Uint8x32) -> Uint8x32 {
    let mask = load_int8x32_array(&f0x32).to_bits()
    let mask16 = mask.reshape_to_uint16s()
    let xe = x.and(mask).reshape_to_uint16s()
    let xo = x.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).reshape_to_uint16s()
    let yo = y.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s()
}

// Uint8x64.mul multiplies corresponding elements of two vectors, modulo 2ⁿ.
// Emulated, CPU Feature: AVX512
export function (x: Uint8x64).mul(y: Uint8x64) -> Uint8x64 {
    let mask = load_int8x64_array(&f0x64).to_bits()
    let mask16 = mask.reshape_to_uint16s()
    let xe = x.and(mask).reshape_to_uint16s()
    let xo = x.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).reshape_to_uint16s()
    let yo = y.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s()
}
