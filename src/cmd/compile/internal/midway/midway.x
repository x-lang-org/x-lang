// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/midway/midway.go
module midway

import internal.buildcfg

function rewrite_sizes() -> [integer] {
    when buildcfg::goarch is {
        "wasm" => {
            return [0, 128]
        }
        "amd64" => {
            return [0, 128, 256, 512]
        }
        "arm64" => {
            return [0, 128]
        }
    }
    return nil
}

const SIMD_PKG = "simd"

const ARCH_FULL_PKG = "simd/internal/bridge"

const ARCH_PKG = "bridge"

const VECTOR_SIZE_FN = "VectorBitSize"

const EMULATED_FN = "Emulated"

function is_simd_type_name(s: string) -> boolean {
    when s is {
        "Int8s" | "Int16s" | "Int32s" | "Int64s" | "Uint8s" | "Uint16s" | "Uint32s" | "Uint64s" | "Mask8s" | "Mask16s" | "Mask32s" | "Mask64s" | "Float32s" | "Float64s" => {
            return true
        }
    }
    return false
}
