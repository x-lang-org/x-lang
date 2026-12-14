// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/internal/bridge/tofrom_amd64.go
module bridge

import simd.archsimd

export function (x: Float32x16).to_arch() -> any {
    return archsimd::float32x16(x)
}

export function (x: Float32x8).to_arch() -> any {
    return archsimd::float32x8(x)
}

export function (x: Float64x4).to_arch() -> any {
    return archsimd::float64x4(x)
}

export function (x: Float64x8).to_arch() -> any {
    return archsimd::float64x8(x)
}

export function (x: Int16x16).to_arch() -> any {
    return archsimd::int16x16(x)
}

export function (x: Int16x32).to_arch() -> any {
    return archsimd::int16x32(x)
}

export function (x: Int32x16).to_arch() -> any {
    return archsimd::int32x16(x)
}

export function (x: Int32x8).to_arch() -> any {
    return archsimd::int32x8(x)
}

export function (x: Int64x4).to_arch() -> any {
    return archsimd::int64x4(x)
}

export function (x: Int64x8).to_arch() -> any {
    return archsimd::int64x8(x)
}

export function (x: Int8x32).to_arch() -> any {
    return archsimd::int8x32(x)
}

export function (x: Int8x64).to_arch() -> any {
    return archsimd::int8x64(x)
}

export function (x: Mask16x16).to_arch() -> any {
    return archsimd::mask16x16(x)
}

export function (x: Mask16x32).to_arch() -> any {
    return archsimd::mask16x32(x)
}

export function (x: Mask32x16).to_arch() -> any {
    return archsimd::mask32x16(x)
}

export function (x: Mask32x8).to_arch() -> any {
    return archsimd::mask32x8(x)
}

export function (x: Mask64x4).to_arch() -> any {
    return archsimd::mask64x4(x)
}

export function (x: Mask64x8).to_arch() -> any {
    return archsimd::mask64x8(x)
}

export function (x: Mask8x32).to_arch() -> any {
    return archsimd::mask8x32(x)
}

export function (x: Mask8x64).to_arch() -> any {
    return archsimd::mask8x64(x)
}

export function (x: Uint16x16).to_arch() -> any {
    return archsimd::uint16x16(x)
}

export function (x: Uint16x32).to_arch() -> any {
    return archsimd::uint16x32(x)
}

export function (x: Uint32x16).to_arch() -> any {
    return archsimd::uint32x16(x)
}

export function (x: Uint32x8).to_arch() -> any {
    return archsimd::uint32x8(x)
}

export function (x: Uint64x4).to_arch() -> any {
    return archsimd::uint64x4(x)
}

export function (x: Uint64x8).to_arch() -> any {
    return archsimd::uint64x8(x)
}

export function (x: Uint8x32).to_arch() -> any {
    return archsimd::uint8x32(x)
}

export function (x: Uint8x64).to_arch() -> any {
    return archsimd::uint8x64(x)
}
