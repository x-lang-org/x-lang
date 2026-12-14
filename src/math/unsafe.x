// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/unsafe.go
module math

import unsafe

// float32bits returns the IEEE 754 binary representation of f,
// with the sign bit of f and the result in the same bit position.
// Float32bits(Float32frombits(x)) == x.
export function float32bits(mutable f: float32) -> uint32 {
    return *((&f) as unsafe::Pointer as &uint32)
}

//go:linkname float32frombits math.Float32frombits
// float32frombits returns the floating-point number corresponding
// to the IEEE 754 binary representation b, with the sign bit of b
// and the result in the same bit position.
// Float32frombits(Float32bits(x)) == x.
export function float32frombits(mutable b: uint32) -> float32 {
    return *((&b) as unsafe::Pointer as &float32)
}

//go:linkname float64bits math.Float64bits
// float64bits returns the IEEE 754 binary representation of f,
// with the sign bit of f and the result in the same bit position,
// and Float64bits(Float64frombits(x)) == x.
export function float64bits(mutable f: float) -> uint64 {
    return *((&f) as unsafe::Pointer as &uint64)
}

//go:linkname float64frombits math.Float64frombits
// float64frombits returns the floating-point number corresponding
// to the IEEE 754 binary representation b, with the sign bit of b
// and the result in the same bit position.
// Float64frombits(Float64bits(x)) == x.
export function float64frombits(mutable b: uint64) -> float {
    return *((&b) as unsafe::Pointer as &float)
}

//go:linkname float32bits math.Float32bits
