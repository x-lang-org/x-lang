// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/internal/obj/s390x/condition_code.go
module s390x

import fmt

// CCMask represents a 4-bit condition code mask. Bits that
// are not part of the mask should be 0.
// Condition code masks represent the 4 possible values of
// the 2-bit condition code as individual bits. Since IBM Z
// is a big-endian platform bits are numbered from left to
// right. The lowest value, 0, is represented by 8 (0b1000)
// and the highest value, 3, is represented by 1 (0b0001).
// Note that condition code values have different semantics
// depending on the instruction that set the condition code.
// The names given here assume that the condition code was
// set by an integer or floating point comparison. Other
// instructions may use these same codes to indicate
// different results such as a carry or overflow.
export type CCMask = uint8

export const NEVER: CCMask = 0

// 1-bit masks
export const EQUAL: CCMask = 1 << 3

export const LESS: CCMask = 1 << 2

export const GREATER: CCMask = 1 << 1

export const UNORDERED: CCMask = 1 << 0

// 2-bit masks
export const EQUAL_OR_UNORDERED: CCMask = EQUAL | UNORDERED

export const LESS_OR_EQUAL: CCMask = LESS | EQUAL

export const LESS_OR_GREATER: CCMask = LESS | GREATER

export const LESS_OR_UNORDERED: CCMask = LESS | UNORDERED

export const GREATER_OR_EQUAL: CCMask = GREATER | EQUAL

export const GREATER_OR_UNORDERED: CCMask = GREATER | UNORDERED

// 3-bit masks
export const NOT_EQUAL: CCMask = ALWAYS ^ EQUAL

export const NOT_LESS: CCMask = ALWAYS ^ LESS

export const NOT_GREATER: CCMask = ALWAYS ^ GREATER

export const NOT_UNORDERED: CCMask = ALWAYS ^ UNORDERED

// 4-bit mask
export const ALWAYS: CCMask = EQUAL | LESS | GREATER | UNORDERED

// useful aliases
export const CARRY: CCMask = GREATER_OR_UNORDERED

export const NO_CARRY: CCMask = LESS_OR_EQUAL

export const BORROW: CCMask = NO_CARRY

export const NO_BORROW: CCMask = CARRY

// CCMask.inverse returns the complement of the condition code mask.
export function (c: CCMask).inverse() -> CCMask {
    return c ^ ALWAYS
}

// CCMask.reverse_comparison swaps the bits at 0b0100 and 0b0010 in the mask,
// reversing the behavior of greater than and less than conditions.
export function (c: CCMask).reverse_comparison() -> CCMask {
    let mutable r = c & EQUAL_OR_UNORDERED
    if c & LESS != 0 {
        r |= GREATER
    }
    if c & GREATER != 0 {
        r |= LESS
    }
    return r
}

export function (c: CCMask).string() -> string {
    when c is {
        NEVER => {
            return "Never"
        }
        EQUAL => {
            return "Equal"
        }
        LESS => {
            return "Less"
        }
        GREATER => {
            return "Greater"
        }
        UNORDERED => {
            return "Unordered"
        }
        EQUAL_OR_UNORDERED => {
            return "EqualOrUnordered"
        }
        LESS_OR_EQUAL => {
            return "LessOrEqual"
        }
        LESS_OR_GREATER => {
            return "LessOrGreater"
        }
        LESS_OR_UNORDERED => {
            return "LessOrUnordered"
        }
        GREATER_OR_EQUAL => {
            return "GreaterOrEqual"
        }
        GREATER_OR_UNORDERED => {
            return "GreaterOrUnordered"
        }
        NOT_EQUAL => {
            return "NotEqual"
        }
        NOT_LESS => {
            return "NotLess"
        }
        NOT_GREATER => {
            return "NotGreater"
        }
        NOT_UNORDERED => {
            return "NotUnordered"
        }
        ALWAYS => {
            return "Always"
        }
    }
    return fmt::sprintf("Invalid (%#x)", c as uint8)
}

export function (CCMask).can_be_an_ssa_aux() {
}
