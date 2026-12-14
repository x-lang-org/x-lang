// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/archsimd/extra_amd64.go
module archsimd

import unsafe as _

//go:linkname clear_avx_upper_bits simd/archsimd.ClearAVXUpperBits
// clear_avx_upper_bits clears the high bits of Y0-Y15 and Z0-Z15 registers.
// It is intended for transitioning from AVX to SSE, eliminating the
// performance penalties caused by false dependencies.
// Note: in the future the compiler may automatically generate the
// instruction, making this function unnecessary.
// Asm: VZEROUPPER, CPU Feature: AVX
export extern function clear_avx_upper_bits()

// Int8x16.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int8x16).is_zero() -> boolean

// Int8x32.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int8x32).is_zero() -> boolean

// Int16x8.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int16x8).is_zero() -> boolean

// Int16x16.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int16x16).is_zero() -> boolean

// Int32x4.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int32x4).is_zero() -> boolean

// Int32x8.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int32x8).is_zero() -> boolean

// Int64x2.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int64x2).is_zero() -> boolean

// Int64x4.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Int64x4).is_zero() -> boolean

// Uint8x16.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint8x16).is_zero() -> boolean

// Uint8x32.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint8x32).is_zero() -> boolean

// Uint16x8.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint16x8).is_zero() -> boolean

// Uint16x16.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint16x16).is_zero() -> boolean

// Uint32x4.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint32x4).is_zero() -> boolean

// Uint32x8.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint32x8).is_zero() -> boolean

// Uint64x2.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint64x2).is_zero() -> boolean

// Uint64x4.is_zero returns true if all elements of x are zeros.
// This method compiles to VPTEST x, x.
// x.And(y).IsZero() and x.AndNot(y).IsZero() will be optimized to VPTEST x, y.
// Asm: VPTEST, CPU Feature: AVX
export extern function (x: Uint64x4).is_zero() -> boolean

// Float32x4.is_nan returns a mask whose elements indicate whether the corresponding
// elements of x are NaN.
// Asm: VCMPPS, CPU Feature: AVX
export extern function (x: Float32x4).is_nan() -> Mask32x4

// Float32x8.is_nan returns a mask whose elements indicate whether the corresponding
// elements of x are NaN.
// Asm: VCMPPS, CPU Feature: AVX
export extern function (x: Float32x8).is_nan() -> Mask32x8

// Float32x16.is_nan returns a mask whose elements indicate whether the corresponding
// elements of x are NaN.
// Asm: VCMPPS, CPU Feature: AVX512
export extern function (x: Float32x16).is_nan() -> Mask32x16

// Float64x2.is_nan returns a mask whose elements indicate whether the corresponding
// elements of x are NaN.
// Asm: VCMPPD, CPU Feature: AVX
export extern function (x: Float64x2).is_nan() -> Mask64x2

// Float64x4.is_nan returns a mask whose elements indicate whether the corresponding
// elements of x are NaN.
// Asm: VCMPPD, CPU Feature: AVX
export extern function (x: Float64x4).is_nan() -> Mask64x4

// Float64x8.is_nan returns a mask whose elements indicate whether the corresponding
// elements of x are NaN.
// Asm: VCMPPD, CPU Feature: AVX512
export extern function (x: Float64x8).is_nan() -> Mask64x8
