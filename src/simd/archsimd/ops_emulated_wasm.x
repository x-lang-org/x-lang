// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && wasm

// Translated from go1.27.5 src/simd/archsimd/ops_emulated_wasm.go
module archsimd

let mutable nn = ([int64; 2]) { -1 << 63, -1 << 63 }

let mutable f0s = ([int8; 16]) { -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0, -1, 0 }

let mutable ff00s = ([int16; 8]) { -1, 0, -1, 0, -1, 0, -1, 0 }

let mutable ffff0000s = ([int32; 4]) { -1, 0, -1, 0 }

// Uint64x2.less return a mask vector of x[i] < y[i]
export function (x: Uint64x2).less(y: Uint64x2) -> Mask64x2 {
    let signs = load_int64x2_array(&nn)
    let ix = x.bits_to_int64().xor(signs)
    let iy = y.bits_to_int64().xor(signs)
    return ix.less(iy)
}

// Uint64x2.less_equal return a mask vector of x[i] <= y[i]
export function (x: Uint64x2).less_equal(y: Uint64x2) -> Mask64x2 {
    let signs = load_int64x2_array(&nn)
    let ix = x.bits_to_int64().xor(signs)
    let iy = y.bits_to_int64().xor(signs)
    return ix.less_equal(iy)
}

// Uint64x2.greater return a mask vector of x[i] > y[i]
export function (x: Uint64x2).greater(y: Uint64x2) -> Mask64x2 {
    let signs = load_int64x2_array(&nn)
    let ix = x.bits_to_int64().xor(signs)
    let iy = y.bits_to_int64().xor(signs)
    return ix.greater(iy)
}

// Uint64x2.greater_equal return a mask vector of x[i] >= y[i]
export function (x: Uint64x2).greater_equal(y: Uint64x2) -> Mask64x2 {
    let signs = load_int64x2_array(&nn)
    let ix = x.bits_to_int64().xor(signs)
    let iy = y.bits_to_int64().xor(signs)
    return ix.greater_equal(iy)
}

// Int64x2.max returns the elementswise maximum of elements in x and y
export function (x: Int64x2).max(y: Int64x2) -> Int64x2 {
    let mask = x.greater(y).to_int64x2()
    return x.and(mask).or(y.and_not(mask))
}

// Int64x2.min returns the elementswise minimum of elements in x and y
export function (x: Int64x2).min(y: Int64x2) -> Int64x2 {
    let mask = x.less(y).to_int64x2()
    return x.and(mask).or(y.and_not(mask))
}

// Uint64x2.max returns the elementswise maximum of elements in x and y
export function (x: Uint64x2).max(y: Uint64x2) -> Uint64x2 {
    let mask = x.greater(y).to_int64x2().to_bits()
    return x.and(mask).or(y.and_not(mask))
}

// Uint64x2.min returns the elementswise minimum of elements in x and y
export function (x: Uint64x2).min(y: Uint64x2) -> Uint64x2 {
    let mask = x.less(y).to_int64x2().to_bits()
    return x.and(mask).or(y.and_not(mask))
}

// Int8x16.mul returns the elementswise product of elements in x and y
export function (x: Int8x16).mul(y: Int8x16) -> Int8x16 {
    let mask = load_int8x16_array(&f0s)
    let mask16 = mask.to_bits().reshape_to_uint16s()
    let xe = x.and(mask).to_bits().reshape_to_uint16s()
    let xo = x.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).to_bits().reshape_to_uint16s()
    let yo = y.and_not(mask).to_bits().reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s().bits_to_int8()
}

// Uint8x16.mul returns the elementswise product of elements in x and y
export function (x: Uint8x16).mul(y: Uint8x16) -> Uint8x16 {
    let mask = load_int8x16_array(&f0s).to_bits()
    let mask16 = mask.reshape_to_uint16s()
    let xe = x.and(mask).reshape_to_uint16s()
    let xo = x.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let ye = y.and(mask).reshape_to_uint16s()
    let yo = y.and_not(mask).reshape_to_uint16s().shift_all_right(8)
    let pe = xe.mul(ye).and(mask16)
    let po = xo.mul(yo).and(mask16).shift_all_left(8)
    return pe.or(po).reshape_to_uint8s()
}

// Int16x8.ones_count returns the number of set bits in each vector element
export function (x: Int16x8).ones_count() -> Int16x8 {
    let mask = load_int8x16_array(&f0s)
    let c = x.to_bits().reshape_to_uint8s().bits_to_int8().ones_count()
    let ce = c.and(mask).to_bits().reshape_to_uint16s().bits_to_int16()
    let co = c.and_not(mask).to_bits().reshape_to_uint16s().bits_to_int16().shift_all_right(8)
    return ce.add(co)
}

// Int32x4.ones_count returns the number of set bits in each vector element
export function (x: Int32x4).ones_count() -> Int32x4 {
    let mask = load_int8x16_array(&f0s)
    let c = x.to_bits().reshape_to_uint8s().bits_to_int8().ones_count()
    let ce = c.and(mask).to_bits().reshape_to_uint16s().bits_to_int16()
    let co = c.and_not(mask).to_bits().reshape_to_uint16s().bits_to_int16().shift_all_right(8)
    let mask16 = load_int16x8_array(&ff00s)
    let y = ce.add(co)
    let ye = y.and(mask16).to_bits().reshape_to_uint32s().bits_to_int32()
    let yo = y.and_not(mask16).to_bits().reshape_to_uint32s().bits_to_int32().shift_all_right(16)
    return ye.add(yo)
}

// Int64x2.ones_count returns the number of set bits in each vector element
export function (x: Int64x2).ones_count() -> Int64x2 {
    let mask = load_int8x16_array(&f0s)
    let c = x.to_bits().reshape_to_uint8s().bits_to_int8().ones_count()
    let ce = c.and(mask).to_bits().reshape_to_uint16s().bits_to_int16()
    let co = c.and_not(mask).to_bits().reshape_to_uint16s().bits_to_int16().shift_all_right(8)
    let mask16 = load_int16x8_array(&ff00s)
    let y = ce.add(co)
    let ye = y.and(mask16).to_bits().reshape_to_uint32s().bits_to_int32()
    let yo = y.and_not(mask16).to_bits().reshape_to_uint32s().bits_to_int32().shift_all_right(16)
    let mask32 = load_int32x4_array(&ffff0000s)
    let z = ye.add(yo)
    let ze = z.and(mask32).to_bits().reshape_to_uint64s().bits_to_int64()
    let zo = z.and_not(mask32).to_bits().reshape_to_uint64s().bits_to_int64().shift_all_right(32)
    return ze.add(zo)
}

// Uint8x16.ones_count returns the number of set bits in each vector element
export function (x: Uint8x16).ones_count() -> Uint8x16 {
    return x.bits_to_int8().ones_count().to_bits()
}

// Uint16x8.ones_count returns the number of set bits in each vector element
export function (x: Uint16x8).ones_count() -> Uint16x8 {
    return x.bits_to_int16().ones_count().to_bits()
}

// Uint32x4.ones_count returns the number of set bits in each vector element
export function (x: Uint32x4).ones_count() -> Uint32x4 {
    return x.bits_to_int32().ones_count().to_bits()
}

// Uint64x2.ones_count returns the number of set bits in each vector element
export function (x: Uint64x2).ones_count() -> Uint64x2 {
    return x.bits_to_int64().ones_count().to_bits()
}

// Float32x4.mul_add returns elementwise x * y + z.
export function (x: Float32x4).mul_add(y: Float32x4, z: Float32x4) -> Float32x4 {
    return x.mul(y).add(z)
}

// Float64x2.mul_add returns elementwise x * y + z.
export function (x: Float64x2).mul_add(y: Float64x2, z: Float64x2) -> Float64x2 {
    return x.mul(y).add(z)
}

// Uint64x2.carryless_multiply_even computes the carryless
// multiplications of selected even halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Emulated
export function (x: Uint64x2).carryless_multiply_even(y: Uint64x2) -> Uint64x2 {
    return x.carryless_multiply(y)
}

// Uint64x2.carryless_multiply_odd computes the carryless
// multiplications of selected odd halves of the elements of x and y.
// A carryless multiplication uses bitwise XOR instead of
// add-with-carry, for example (in base two):
// 11 * 11 = 11 * (10 ^ 1) = (11 * 10) ^ (11 * 1) = 110 ^ 11 = 101
// This also models multiplication of polynomials with coefficients
// from GF(2) -- 11 * 11 models (x+1)*(x+1) = x**2 + (1^1)x + 1 =
// x**2 + 0x + 1 = x**2 + 1 modeled by 101.  (Note that "+" adds
// polynomial terms, but coefficients "add" with XOR.)
// Emulated
export function (mutable x: Uint64x2).carryless_multiply_odd(mutable y: Uint64x2) -> Uint64x2 {
    x = x.set_elem(0, x.get_elem(1))
    y = y.set_elem(0, x.get_elem(1))
    return x.carryless_multiply(y)
}
