// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/internal/bridge/tofrom_128.go
module bridge

import simd.archsimd

export function (x: Float32x4).to_arch() -> any {
    return x as archsimd::Float32x4
}

export function (x: Float64x2).to_arch() -> any {
    return x as archsimd::Float64x2
}

export function (x: Int16x8).to_arch() -> any {
    return x as archsimd::Int16x8
}

export function (x: Int32x4).to_arch() -> any {
    return x as archsimd::Int32x4
}

export function (x: Int64x2).to_arch() -> any {
    return x as archsimd::Int64x2
}

export function (x: Int8x16).to_arch() -> any {
    return x as archsimd::Int8x16
}

export function (x: Mask16x8).to_arch() -> any {
    return x as archsimd::Mask16x8
}

export function (x: Mask32x4).to_arch() -> any {
    return x as archsimd::Mask32x4
}

export function (x: Mask64x2).to_arch() -> any {
    return x as archsimd::Mask64x2
}

export function (x: Mask8x16).to_arch() -> any {
    return x as archsimd::Mask8x16
}

export function (x: Uint16x8).to_arch() -> any {
    return x as archsimd::Uint16x8
}

export function (x: Uint32x4).to_arch() -> any {
    return x as archsimd::Uint32x4
}

export function (x: Uint64x2).to_arch() -> any {
    return x as archsimd::Uint64x2
}

export function (x: Uint8x16).to_arch() -> any {
    return x as archsimd::Uint8x16
}
