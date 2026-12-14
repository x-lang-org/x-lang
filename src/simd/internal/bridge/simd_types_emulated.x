// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.simd && (amd64 || wasm || arm64)

// Translated from go1.27.5 src/simd/internal/bridge/simd_types_emulated.go
module bridge

struct Simd {
    _pad0: [(&Simd) -> &Simd; 0],
}

// Int8s represents a 128-bit vector of 16 int8 elements.
export struct Int8s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Int16s represents a 128-bit vector of 8 int16 elements.
export struct Int16s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Int32s represents a 128-bit vector of 4 int32 elements.
export struct Int32s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Int64s represents a 128-bit vector of 2 int64 elements.
export struct Int64s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Uint8s represents a 128-bit vector of 16 uint8 elements.
export struct Uint8s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Uint16s represents a 128-bit vector of 8 uint16 elements.
export struct Uint16s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Uint32s represents a 128-bit vector of 4 uint32 elements.
export struct Uint32s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Uint64s represents a 128-bit vector of 2 uint64 elements.
export struct Uint64s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Float32s represents a 128-bit vector of 4 float32 elements.
export struct Float32s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Float64s represents a 128-bit vector of 2 float64 elements.
export struct Float64s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Mask8s represents a 128-bit mask vector for 16 int8/uint8 elements.
export struct Mask8s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Mask16s represents a 128-bit mask vector for 8 int16/uint16 elements.
export struct Mask16s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Mask32s represents a 128-bit mask vector for 4 int32/uint32/float32 elements.
export struct Mask32s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}

// Mask64s represents a 128-bit mask vector for 2 int64/uint64/float64 elements.
export struct Mask64s {
    _simd: Simd,
    a: uint64,
    b: uint64,
}
