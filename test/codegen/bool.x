// asmcheck
// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/codegen/bool.x
module codegen

import math.bits

function convert_neq0_b(x: uint8, c: boolean) -> boolean {
    let b = x & 1 != 0
    return c and b
}

function convert_neq0_w(x: uint16, c: boolean) -> boolean {
    let b = x & 1 != 0
    return c and b
}

function convert_neq0_l(x: uint32, c: boolean) -> boolean {
    let b = x & 1 != 0
    return c and b
}

function convert_neq0_q(x: uint64, c: boolean) -> boolean {
    let b = x & 1 != 0
    return c and b
}

function convert_neq_bool32(x: uint32) -> boolean {
    return x & 1 != 0
}

function convert_eq_bool32(x: uint32) -> boolean {
    return x & 1 == 0
}

function convert_neq_bool64(x: uint64) -> boolean {
    return x & 1 != 0
}

function convert_eq_bool64(x: uint64) -> boolean {
    return x & 1 == 0
}

function phi_and(a: boolean, b: boolean) -> boolean {
    let mutable x: boolean = false
    if a {
        x = b
    } else {
        x = a
    }
    return x
}

function phi_or(a: boolean, b: boolean) -> boolean {
    let mutable x: boolean = false
    if a {
        x = a
    } else {
        x = b
    }
    return x
}

export function test_set_eq64(x: uint64, y: uint64) -> boolean {
    let b = x == y
    return b
}

export function test_set_neq64(x: uint64, y: uint64) -> boolean {
    let b = x != y
    return b
}

export function test_set_lt64(x: uint64, y: uint64) -> boolean {
    let b = x < y
    return b
}

export function test_set_le64(x: uint64, y: uint64) -> boolean {
    let b = x <= y
    return b
}

export function test_set_gt64(x: uint64, y: uint64) -> boolean {
    let b = x > y
    return b
}

export function test_set_ge64(x: uint64, y: uint64) -> boolean {
    let b = x >= y
    return b
}

export function test_set_lt_fp64(x: float, y: float) -> boolean {
    let b = x < y
    return b
}

export function test_set_le_fp64(x: float, y: float) -> boolean {
    let b = x <= y
    return b
}

export function test_set_gt_fp64(x: float, y: float) -> boolean {
    let b = x > y
    return b
}

export function test_set_ge_fp64(x: float, y: float) -> boolean {
    let b = x >= y
    return b
}

export function test_set_inv_eq64(x: uint64, y: uint64) -> boolean {
    let b = not (x == y)
    return b
}

export function test_set_inv_neq64(x: uint64, y: uint64) -> boolean {
    let b = not (x != y)
    return b
}

export function test_set_inv_lt64(x: uint64, y: uint64) -> boolean {
    let b = not (x < y)
    return b
}

export function test_set_inv_le64(x: uint64, y: uint64) -> boolean {
    let b = not (x <= y)
    return b
}

export function test_set_inv_gt64(x: uint64, y: uint64) -> boolean {
    let b = not (x > y)
    return b
}

export function test_set_inv_ge64(x: uint64, y: uint64) -> boolean {
    let b = not (x >= y)
    return b
}

export function test_set_inv_eq_fp64(x: float, y: float) -> boolean {
    let b = not (x == y)
    return b
}

export function test_set_inv_neq_fp64(x: float, y: float) -> boolean {
    let b = not (x != y)
    return b
}

export function test_set_inv_lt_fp64(x: float, y: float) -> boolean {
    let b = not (x < y)
    return b
}

export function test_set_inv_le_fp64(x: float, y: float) -> boolean {
    let b = not (x <= y)
    return b
}

export function test_set_inv_gt_fp64(x: float, y: float) -> boolean {
    let b = not (x > y)
    return b
}

export function test_set_inv_ge_fp64(x: float, y: float) -> boolean {
    let b = not (x >= y)
    return b
}

export function test_logical_compare_zero(mutable x: &[uint64; 64]) {
    let mutable b = x[0] & 3
    if b != 0 {
        x[0] = b
    }
    b = x[1] & x[2]
    if b != 0 {
        x[1] = b
    }
    b = x[1] & ~x[2]
    if b != 0 {
        x[1] = b
    }
    b = x[3] | x[4]
    if b != 0 {
        x[3] = b
    }
    b = x[5] - x[6]
    if b != 0 {
        x[5] = b
    }
    b = ~(x[5] | x[6])
    if b != 0 {
        x[5] = b
    }
    b = x[7] ^ x[8]
    if b != 0 {
        x[7] = b
    }
    b = x[9] + x[10]
    if b != 0 {
        x[9] = b
    }
    b = -x[11]
    if b != 0 {
        x[11] = b
    }
    b = bits::leading_zeros64(x[12]) as uint64
    if b != 0 {
        x[12] = b
    }
    let c = (x[12] as int64) + 4
    if c <= 0 {
        x[12] = c as uint64
    }
    let (hi, _) = bits::mul64(x[13], x[14])
    if hi != 0 {
        x[14] = hi
    }
}

function constant_write(b: boolean, mutable p: &boolean) {
    if b {
        *p = b
    }
}

function bool_compare1(p: &boolean, q: &boolean) -> integer {
    if *p == *q {
        return 5
    }
    return 7
}

function bool_compare2(p: &boolean, q: &boolean) -> integer {
    if *p != *q {
        return 5
    }
    return 7
}
