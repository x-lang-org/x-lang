// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/s390x/rotate.go
module s390x

import math.bits

// RotateParams represents the immediates required for a "rotate
// then ... selected bits instruction".
// The Start and End values are the indexes that represent
// the masked region. They are inclusive and are in big-
// endian order (bit 0 is the MSB, bit 63 is the LSB). They
// may wrap around.
// Some examples:
// Masked region             | Start | End
// --------------------------+-------+----
// 0x00_00_00_00_00_00_00_0f | 60    | 63
// 0xf0_00_00_00_00_00_00_00 | 0     | 3
// 0xf0_00_00_00_00_00_00_0f | 60    | 3
// The Amount value represents the amount to rotate the
// input left by. Note that this rotation is performed
// before the masked region is used.
export struct RotateParams {
    export start: uint8,
    export end: uint8,
    export amount: uint8,
}

// new_rotate_params creates a set of parameters representing a
// rotation left by the amount provided and a selection of the bits
// between the provided start and end indexes (inclusive).
// The start and end indexes and the rotation amount must all
// be in the range 0-63 inclusive or this function will panic.
export function new_rotate_params(start: uint8, end: uint8, amount: uint8) -> RotateParams {
    if start & ~(63 as byte) != 0 {
        panic("start out of bounds")
    }
    if end & ~(63 as byte) != 0 {
        panic("end out of bounds")
    }
    if amount & ~(63 as byte) != 0 {
        panic("amount out of bounds")
    }
    return RotateParams { start: start, end: end, amount: amount }
}

// RotateParams.rotate_left generates a new set of parameters with the rotation amount
// increased by the given value. The selected bits are left unchanged.
export function (mutable r: RotateParams).rotate_left(amount: uint8) -> RotateParams {
    r.amount += amount
    r.amount &= 63
    return r
}

// RotateParams.out_mask provides a mask representing the selected bits.
export function (r: RotateParams).out_mask() -> uint64 {
    let z = (63 - r.end + r.start) & 63
    return bits::rotate_left64(~(0 as uint64) << z, -(r.start as integer))
}

// RotateParams.in_mask provides a mask representing the selected bits relative
// to the source value (i.e. pre-rotation).
export function (r: RotateParams).in_mask() -> uint64 {
    return bits::rotate_left64(r.out_mask(), -(r.amount as integer))
}

// RotateParams.out_merge tries to generate a new set of parameters representing
// the intersection between the selected bits and the provided mask.
// If the intersection is unrepresentable (0 or not contiguous) nil
// will be returned.
export function (mutable r: RotateParams).out_merge(mutable mask: uint64) -> &RotateParams {
    mask &= r.out_mask()
    if mask == 0 {
        return nil
    }
    let o = bits::leading_zeros64(~mask)
    mask = bits::rotate_left64(mask, o)
    let z = bits::leading_zeros64(mask)
    mask = bits::rotate_left64(mask, z)
    let l = bits::leading_zeros64(~mask)
    if l + bits::trailing_zeros64(mask) != 64 {
        return nil
    }
    r.start = ((o + z) as uint8) & 63
    r.end = (r.start + (l as uint8) - 1) & 63
    return &r
}

// RotateParams.in_merge tries to generate a new set of parameters representing
// the intersection between the selected bits and the provided mask
// as applied to the source value (i.e. pre-rotation).
// If the intersection is unrepresentable (0 or not contiguous) nil
// will be returned.
export function (r: RotateParams).in_merge(mask: uint64) -> &RotateParams {
    return r.out_merge(bits::rotate_left64(mask, r.amount as integer))
}

export function (RotateParams).can_be_an_ssa_aux() {
}
