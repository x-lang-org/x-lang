// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/abi/bounds.go
module abi

import unsafe as _

// This type and constants are for encoding different
// kinds of bounds check failures.
export type BoundsErrorCode = uint8

export const BOUNDS_INDEX: BoundsErrorCode = 0

export const BOUNDS_SLICE_ALEN: BoundsErrorCode = 1

export const BOUNDS_SLICE_ACAP: BoundsErrorCode = 2

export const BOUNDS_SLICE_B: BoundsErrorCode = 3

export const BOUNDS_SLICE3_ALEN: BoundsErrorCode = 4

export const BOUNDS_SLICE3_ACAP: BoundsErrorCode = 5

export const BOUNDS_SLICE3_B: BoundsErrorCode = 6

export const BOUNDS_SLICE3_C: BoundsErrorCode = 7

export const BOUNDS_CONVERT: BoundsErrorCode = 8

const NUM_BOUNDS_CODES: BoundsErrorCode = 9

export const BOUNDS_MAX_REG = 15

export const BOUNDS_MAX_CONST = 31

//go:linkname bounds_encode internal/abi.BoundsEncode
// Encode bounds failure information into an integer for PCDATA_PanicBounds.
// Register numbers must be in 0-15. Constants must be in 0-31.
export function bounds_encode(code: BoundsErrorCode, signed: boolean, x_is_reg: boolean, y_is_reg: boolean, x_val: integer, y_val: integer) -> integer {
    let mutable c = 0 as integer
    if x_is_reg {
        c |= 1 << 0
        if signed {
            c |= 1 << 2
        }
        if x_val < 0 or x_val > BOUNDS_MAX_REG {
            panic("bad xReg")
        }
        c |= x_val << 3
    } else {
        if x_val < 0 or x_val > BOUNDS_MAX_CONST {
            panic("bad xConst")
        }
        c |= x_val << 2
    }
    if y_is_reg {
        c |= 1 << 1
        if y_val < 0 or y_val > BOUNDS_MAX_REG {
            panic("bad yReg")
        }
        c |= y_val << 7
    } else {
        if y_val < 0 or y_val > BOUNDS_MAX_CONST {
            panic("bad yConst")
        }
        c |= y_val << 7
    }
    return c * (NUM_BOUNDS_CODES as integer) + (code as integer)
}

//go:linkname bounds_decode internal/abi.BoundsDecode
export function bounds_decode(v: integer) -> (BoundsErrorCode, boolean, boolean, boolean, integer, integer) {
    let mutable code: BoundsErrorCode = 0
    let mutable signed: boolean = false
    let mutable x_is_reg: boolean = false
    let mutable y_is_reg: boolean = false
    let mutable x_val: integer = 0
    let mutable y_val: integer = 0
    code = (v % (NUM_BOUNDS_CODES as integer)) as BoundsErrorCode
    let mutable c = v / (NUM_BOUNDS_CODES as integer)
    x_is_reg = c & 1 != 0
    c >>= 1
    y_is_reg = c & 1 != 0
    c >>= 1
    if x_is_reg {
        signed = c & 1 != 0
        c >>= 1
        x_val = c & 0xf
        c >>= 4
    } else {
        x_val = c & 0x1f
        c >>= 5
    }
    if y_is_reg {
        y_val = c & 0xf
        c >>= 4
    } else {
        y_val = c & 0x1f
        c >>= 5
    }
    if c != 0 {
        panic("BoundsDecode decoding error")
    }
    return (code, signed, x_is_reg, y_is_reg, x_val, y_val)
}
