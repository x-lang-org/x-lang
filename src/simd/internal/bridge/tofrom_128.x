// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/internal/bridge/tofrom_128.go
module bridge

import simd.archsimd

export function (x: Float32x4).to_arch() -> any {
    return archsimd::float32x4(x)
}

export function (x: Float64x2).to_arch() -> any {
    return archsimd::float64x2(x)
}

export function (x: Int16x8).to_arch() -> any {
    return archsimd::int16x8(x)
}

export function (x: Int32x4).to_arch() -> any {
    return archsimd::int32x4(x)
}

export function (x: Int64x2).to_arch() -> any {
    return archsimd::int64x2(x)
}

export function (x: Int8x16).to_arch() -> any {
    return archsimd::int8x16(x)
}

export function (x: Mask16x8).to_arch() -> any {
    return archsimd::mask16x8(x)
}

export function (x: Mask32x4).to_arch() -> any {
    return archsimd::mask32x4(x)
}

export function (x: Mask64x2).to_arch() -> any {
    return archsimd::mask64x2(x)
}

export function (x: Mask8x16).to_arch() -> any {
    return archsimd::mask8x16(x)
}

export function (x: Uint16x8).to_arch() -> any {
    return archsimd::uint16x8(x)
}

export function (x: Uint32x4).to_arch() -> any {
    return archsimd::uint32x4(x)
}

export function (x: Uint64x2).to_arch() -> any {
    return archsimd::uint64x2(x)
}

export function (x: Uint8x16).to_arch() -> any {
    return archsimd::uint8x16(x)
}
