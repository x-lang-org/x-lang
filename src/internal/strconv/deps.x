// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/strconv/deps.go
module strconv

import unsafe

function float64frombits(mutable b: uint64) -> float {
    return *((&b) as unsafe::Pointer as &float)
}

function float32frombits(mutable b: uint32) -> float32 {
    return *((&b) as unsafe::Pointer as &float32)
}

function float64bits(mutable f: float) -> uint64 {
    return *((&f) as unsafe::Pointer as &uint64)
}

function float32bits(mutable f: float32) -> uint32 {
    return *((&f) as unsafe::Pointer as &uint32)
}

function inf(sign: integer) -> float {
    let mutable v: uint64 = 0
    if sign >= 0 {
        v = 0x7FF0000000000000
    } else {
        v = 0xFFF0000000000000
    }
    return float64frombits(v)
}

function is_nan(f: float) -> boolean {
    return f != f
}

function nan() -> float {
    return float64frombits(0x7FF8000000000001)
}
