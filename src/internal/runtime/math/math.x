// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/runtime/math/math.go
module math

import internal.goarch
import unsafe as _

export const MAX_UINT16 = ~(0 as uint16)

export const MAX_UINT32 = ~(0 as uint32)

export const MAX_UINT64 = ~(0 as uint64)

export const MAX_UINTPTR = ~(0 as uintptr)

export const MAX_INT64 = (MAX_UINT64 >> 1) as int64

//go:linkname mul_uintptr internal/runtime/math.MulUintptr
// mul_uintptr returns a * b and whether the multiplication overflowed.
// On supported platforms this is an intrinsic lowered by the compiler.
export function mul_uintptr(a: uintptr, b: uintptr) -> (uintptr, boolean) {
    if a | b < 1 << (4 * goarch::PTR_SIZE) or a == 0 {
        return (a * b, false)
    }
    let overflow = b > MAX_UINTPTR / a
    return (a * b, overflow)
}

//go:linkname add64 internal/runtime/math.Add64
// add64 returns the sum with carry of x, y and carry: sum = x + y + carry.
// The carry input must be 0 or 1; otherwise the behavior is undefined.
// The carryOut output is guaranteed to be 0 or 1.
// This function's execution time does not depend on the inputs.
// On supported platforms this is an intrinsic lowered by the compiler.
export function add64(x: uint64, y: uint64, carry: uint64) -> (uint64, uint64) {
    let mutable sum: uint64 = 0
    let mutable carry_out: uint64 = 0
    sum = x + y + carry
    carry_out = ((x & y) | ((x | y) & ~sum)) >> 63
    return (sum, carry_out)
}
