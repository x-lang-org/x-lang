// Copyright (c) 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/fe_generic.go
module field

import math.bits
import unsafe as _

// Uint128 holds a 128-bit number as two 64-bit limbs, for use with the
// bits.Mul64 and bits.Add64 intrinsics.
struct Uint128 {
    lo: uint64,
    hi: uint64,
}

// mul returns a * b.
function mul(a: uint64, b: uint64) -> Uint128 {
    let (hi, lo) = bits::mul64(a, b)
    return Uint128 { lo: lo, hi: hi }
}

//go:linkname add_mul crypto/internal/fips140/edwards25519/field.addMul
// add_mul returns v + a * b.
function add_mul(v: Uint128, a: uint64, b: uint64) -> Uint128 {
    let (mutable hi, mutable lo) = bits::mul64(a, b)
    let mutable c: uint64 = 0
    (lo, c) = bits::add64(lo, v.lo, 0)
    (hi, _) = bits::add64(hi, v.hi, c)
    return Uint128 { lo: lo, hi: hi }
}

// mul19 returns v * 19.
function mul19(v: uint64) -> uint64 {
    return v + ((v + (v << 3)) << 1)
}

//go:linkname add_mul19 crypto/internal/fips140/edwards25519/field.addMul19
// add_mul19 returns v + 19 * a * b, where a and b are at most 52 bits.
function add_mul19(v: Uint128, a: uint64, b: uint64) -> Uint128 {
    let (mutable hi, mutable lo) = bits::mul64(mul19(a), b)
    let mutable c: uint64 = 0
    (lo, c) = bits::add64(lo, v.lo, 0)
    (hi, _) = bits::add64(hi, v.hi, c)
    return Uint128 { lo: lo, hi: hi }
}

//go:linkname add_mul38 crypto/internal/fips140/edwards25519/field.addMul38
// add_mul38 returns v + 38 * a * b, where a and b are at most 52 bits.
function add_mul38(v: Uint128, a: uint64, b: uint64) -> Uint128 {
    let (mutable hi, mutable lo) = bits::mul64(mul19(a), b * 2)
    let mutable c: uint64 = 0
    (lo, c) = bits::add64(lo, v.lo, 0)
    (hi, _) = bits::add64(hi, v.hi, c)
    return Uint128 { lo: lo, hi: hi }
}

//go:linkname shift_right_by51 crypto/internal/fips140/edwards25519/field.shiftRightBy51
// shift_right_by51 returns a >> 51. a is assumed to be at most 115 bits.
function shift_right_by51(a: Uint128) -> uint64 {
    return (a.hi << (64 - 51)) | (a.lo >> 51)
}

//go:linkname fe_mul_generic crypto/internal/fips140/edwards25519/field.feMulGeneric
function fe_mul_generic(mutable v: &Element, a: &Element, b: &Element) {
    let a0 = a.l0
    let a1 = a.l1
    let a2 = a.l2
    let a3 = a.l3
    let a4 = a.l4
    let b0 = b.l0
    let b1 = b.l1
    let b2 = b.l2
    let b3 = b.l3
    let b4 = b.l4
    let mutable r0 = mul(a0, b0)
    r0 = add_mul19(r0, a1, b4)
    r0 = add_mul19(r0, a2, b3)
    r0 = add_mul19(r0, a3, b2)
    r0 = add_mul19(r0, a4, b1)
    let mutable r1 = mul(a0, b1)
    r1 = add_mul(r1, a1, b0)
    r1 = add_mul19(r1, a2, b4)
    r1 = add_mul19(r1, a3, b3)
    r1 = add_mul19(r1, a4, b2)
    let mutable r2 = mul(a0, b2)
    r2 = add_mul(r2, a1, b1)
    r2 = add_mul(r2, a2, b0)
    r2 = add_mul19(r2, a3, b4)
    r2 = add_mul19(r2, a4, b3)
    let mutable r3 = mul(a0, b3)
    r3 = add_mul(r3, a1, b2)
    r3 = add_mul(r3, a2, b1)
    r3 = add_mul(r3, a3, b0)
    r3 = add_mul19(r3, a4, b4)
    let mutable r4 = mul(a0, b4)
    r4 = add_mul(r4, a1, b3)
    r4 = add_mul(r4, a2, b2)
    r4 = add_mul(r4, a3, b1)
    r4 = add_mul(r4, a4, b0)
    let c0 = shift_right_by51(r0)
    let c1 = shift_right_by51(r1)
    let c2 = shift_right_by51(r2)
    let c3 = shift_right_by51(r3)
    let c4 = shift_right_by51(r4)
    let rr0 = (r0.lo & MASK_LOW51_BITS) + mul19(c4)
    let rr1 = (r1.lo & MASK_LOW51_BITS) + c0
    let rr2 = (r2.lo & MASK_LOW51_BITS) + c1
    let rr3 = (r3.lo & MASK_LOW51_BITS) + c2
    let rr4 = (r4.lo & MASK_LOW51_BITS) + c3
    v.l0 = (rr0 & MASK_LOW51_BITS) + mul19(rr4 >> 51)
    v.l1 = (rr1 & MASK_LOW51_BITS) + (rr0 >> 51)
    v.l2 = (rr2 & MASK_LOW51_BITS) + (rr1 >> 51)
    v.l3 = (rr3 & MASK_LOW51_BITS) + (rr2 >> 51)
    v.l4 = (rr4 & MASK_LOW51_BITS) + (rr3 >> 51)
}

//go:linkname fe_square crypto/internal/fips140/edwards25519/field.feSquare
function fe_square(mutable v: &Element, a: &Element) {
    let l0 = a.l0
    let l1 = a.l1
    let l2 = a.l2
    let l3 = a.l3
    let l4 = a.l4
    let mutable r0 = mul(l0, l0)
    r0 = add_mul38(r0, l1, l4)
    r0 = add_mul38(r0, l2, l3)
    let mutable r1 = mul(l0 * 2, l1)
    r1 = add_mul38(r1, l2, l4)
    r1 = add_mul19(r1, l3, l3)
    let mutable r2 = mul(l0 * 2, l2)
    r2 = add_mul(r2, l1, l1)
    r2 = add_mul38(r2, l3, l4)
    let mutable r3 = mul(l0 * 2, l3)
    r3 = add_mul(r3, l1 * 2, l2)
    r3 = add_mul19(r3, l4, l4)
    let mutable r4 = mul(l0 * 2, l4)
    r4 = add_mul(r4, l1 * 2, l3)
    r4 = add_mul(r4, l2, l2)
    let c0 = shift_right_by51(r0)
    let c1 = shift_right_by51(r1)
    let c2 = shift_right_by51(r2)
    let c3 = shift_right_by51(r3)
    let c4 = shift_right_by51(r4)
    let rr0 = (r0.lo & MASK_LOW51_BITS) + mul19(c4)
    let rr1 = (r1.lo & MASK_LOW51_BITS) + c0
    let rr2 = (r2.lo & MASK_LOW51_BITS) + c1
    let rr3 = (r3.lo & MASK_LOW51_BITS) + c2
    let rr4 = (r4.lo & MASK_LOW51_BITS) + c3
    v.l0 = (rr0 & MASK_LOW51_BITS) + mul19(rr4 >> 51)
    v.l1 = (rr1 & MASK_LOW51_BITS) + (rr0 >> 51)
    v.l2 = (rr2 & MASK_LOW51_BITS) + (rr1 >> 51)
    v.l3 = (rr3 & MASK_LOW51_BITS) + (rr2 >> 51)
    v.l4 = (rr4 & MASK_LOW51_BITS) + (rr3 >> 51)
}

//go:linkname fe_square_n crypto/internal/fips140/edwards25519/field.feSquareN
// fe_square_n squares a n times and writes the result to v.
// It uses local variables to keep limbs in registers.
function fe_square_n(mutable v: &Element, a: &Element, n: integer) {
    let mutable l0 = a.l0
    let mutable l1 = a.l1
    let mutable l2 = a.l2
    let mutable l3 = a.l3
    let mutable l4 = a.l4
    for _ in 0..<n {
        let mutable r0 = mul(l0, l0)
        r0 = add_mul38(r0, l1, l4)
        r0 = add_mul38(r0, l2, l3)
        let mutable r1 = mul(l0 * 2, l1)
        r1 = add_mul38(r1, l2, l4)
        r1 = add_mul19(r1, l3, l3)
        let mutable r2 = mul(l0 * 2, l2)
        r2 = add_mul(r2, l1, l1)
        r2 = add_mul38(r2, l3, l4)
        let mutable r3 = mul(l0 * 2, l3)
        r3 = add_mul(r3, l1 * 2, l2)
        r3 = add_mul19(r3, l4, l4)
        let mutable r4 = mul(l0 * 2, l4)
        r4 = add_mul(r4, l1 * 2, l3)
        r4 = add_mul(r4, l2, l2)
        let c0 = shift_right_by51(r0)
        let c1 = shift_right_by51(r1)
        let c2 = shift_right_by51(r2)
        let c3 = shift_right_by51(r3)
        let c4 = shift_right_by51(r4)
        let rr0 = (r0.lo & MASK_LOW51_BITS) + mul19(c4)
        let rr1 = (r1.lo & MASK_LOW51_BITS) + c0
        let rr2 = (r2.lo & MASK_LOW51_BITS) + c1
        let rr3 = (r3.lo & MASK_LOW51_BITS) + c2
        let rr4 = (r4.lo & MASK_LOW51_BITS) + c3
        l0 = (rr0 & MASK_LOW51_BITS) + mul19(rr4 >> 51)
        l1 = (rr1 & MASK_LOW51_BITS) + (rr0 >> 51)
        l2 = (rr2 & MASK_LOW51_BITS) + (rr1 >> 51)
        l3 = (rr3 & MASK_LOW51_BITS) + (rr2 >> 51)
        l4 = (rr4 & MASK_LOW51_BITS) + (rr3 >> 51)
    }
    v.l0 = l0
    v.l1 = l1
    v.l2 = l2
    v.l3 = l3
    v.l4 = l4
}

// Element.carry_propagate brings the limbs below 52 bits by applying the reduction
// identity (a * 2²⁵⁵ + b = a * 19 + b) to the l4 carry.
function (mutable v: &Element).carry_propagate() -> &Element {
    let l0 = v.l0
    v.l0 = (v.l0 & MASK_LOW51_BITS) + mul19(v.l4 >> 51)
    v.l4 = (v.l4 & MASK_LOW51_BITS) + (v.l3 >> 51)
    v.l3 = (v.l3 & MASK_LOW51_BITS) + (v.l2 >> 51)
    v.l2 = (v.l2 & MASK_LOW51_BITS) + (v.l1 >> 51)
    v.l1 = (v.l1 & MASK_LOW51_BITS) + (l0 >> 51)
    return v
}
