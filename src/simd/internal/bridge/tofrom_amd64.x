// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && amd64

// Translated from go1.27.5 src/simd/internal/bridge/tofrom_amd64.go
module bridge

import simd.archsimd

export function (x: Float32x16).to_arch() -> any {
    return x as archsimd::Float32x16
}

export function (x: Float32x8).to_arch() -> any {
    return x as archsimd::Float32x8
}

export function (x: Float64x4).to_arch() -> any {
    return x as archsimd::Float64x4
}

export function (x: Float64x8).to_arch() -> any {
    return x as archsimd::Float64x8
}

export function (x: Int16x16).to_arch() -> any {
    return x as archsimd::Int16x16
}

export function (x: Int16x32).to_arch() -> any {
    return x as archsimd::Int16x32
}

export function (x: Int32x16).to_arch() -> any {
    return x as archsimd::Int32x16
}

export function (x: Int32x8).to_arch() -> any {
    return x as archsimd::Int32x8
}

export function (x: Int64x4).to_arch() -> any {
    return x as archsimd::Int64x4
}

export function (x: Int64x8).to_arch() -> any {
    return x as archsimd::Int64x8
}

export function (x: Int8x32).to_arch() -> any {
    return x as archsimd::Int8x32
}

export function (x: Int8x64).to_arch() -> any {
    return x as archsimd::Int8x64
}

export function (x: Mask16x16).to_arch() -> any {
    return x as archsimd::Mask16x16
}

export function (x: Mask16x32).to_arch() -> any {
    return x as archsimd::Mask16x32
}

export function (x: Mask32x16).to_arch() -> any {
    return x as archsimd::Mask32x16
}

export function (x: Mask32x8).to_arch() -> any {
    return x as archsimd::Mask32x8
}

export function (x: Mask64x4).to_arch() -> any {
    return x as archsimd::Mask64x4
}

export function (x: Mask64x8).to_arch() -> any {
    return x as archsimd::Mask64x8
}

export function (x: Mask8x32).to_arch() -> any {
    return x as archsimd::Mask8x32
}

export function (x: Mask8x64).to_arch() -> any {
    return x as archsimd::Mask8x64
}

export function (x: Uint16x16).to_arch() -> any {
    return x as archsimd::Uint16x16
}

export function (x: Uint16x32).to_arch() -> any {
    return x as archsimd::Uint16x32
}

export function (x: Uint32x16).to_arch() -> any {
    return x as archsimd::Uint32x16
}

export function (x: Uint32x8).to_arch() -> any {
    return x as archsimd::Uint32x8
}

export function (x: Uint64x4).to_arch() -> any {
    return x as archsimd::Uint64x4
}

export function (x: Uint64x8).to_arch() -> any {
    return x as archsimd::Uint64x8
}

export function (x: Uint8x32).to_arch() -> any {
    return x as archsimd::Uint8x32
}

export function (x: Uint8x64).to_arch() -> any {
    return x as archsimd::Uint8x64
}
