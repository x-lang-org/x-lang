// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build goexperiment.simd && (amd64 || wasm || arm64)

// X 0.0.1 — src/simd/internal/bridge/tofrom_emulated.x
module bridge

export function (x: Float32s).to_arch() -> any {
    return x
}

export function (x: Float64s).to_arch() -> any {
    return x
}

export function (x: Int16s).to_arch() -> any {
    return x
}

export function (x: Int32s).to_arch() -> any {
    return x
}

export function (x: Int64s).to_arch() -> any {
    return x
}

export function (x: Int8s).to_arch() -> any {
    return x
}

export function (x: Mask16s).to_arch() -> any {
    return x
}

export function (x: Mask32s).to_arch() -> any {
    return x
}

export function (x: Mask64s).to_arch() -> any {
    return x
}

export function (x: Mask8s).to_arch() -> any {
    return x
}

export function (x: Uint16s).to_arch() -> any {
    return x
}

export function (x: Uint32s).to_arch() -> any {
    return x
}

export function (x: Uint64s).to_arch() -> any {
    return x
}

export function (x: Uint8s).to_arch() -> any {
    return x
}
