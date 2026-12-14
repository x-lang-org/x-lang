// Copyright (c) 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package field implements fast arithmetic modulo 2^255-19.

// Translated from go1.27.5 src/crypto/internal/fips140/edwards25519/field/fe.go
module field

import crypto.internal.fips140.check as _
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import errors
import math.bits
import unsafe as _

// Element represents an element of the field GF(2^255-19). Note that this
// is not a cryptographically secure group, and should only be used to interact
// with edwards25519.Point coordinates.
// This type works similarly to math/big.Int, and all arguments and receivers
// are allowed to alias.
// The zero value is a valid zero element.
export struct Element {
    l0: uint64,
    l1: uint64,
    l2: uint64,
    l3: uint64,
    l4: uint64,
}

const MASK_LOW51_BITS: uint64 = (1 << 51) - 1

//go:linkname fe_zero crypto/internal/fips140/edwards25519/field.feZero
let fe_zero = &Element { l0: 0, l1: 0, l2: 0, l3: 0, l4: 0 }

// Element.zero sets v = 0, and returns v.
export function (mutable v: &Element).zero() -> &Element {
    *v = *fe_zero
    return v
}

//go:linkname fe_one crypto/internal/fips140/edwards25519/field.feOne
let fe_one = &Element { l0: 1, l1: 0, l2: 0, l3: 0, l4: 0 }

// Element.one sets v = 1, and returns v.
export function (mutable v: &Element).one() -> &Element {
    *v = *fe_one
    return v
}

// Element.reduce reduces v modulo 2^255 - 19 and returns it.
function (mutable v: &Element).reduce() -> &Element {
    v.carry_propagate()
    let mutable c = (v.l0 + 19) >> 51
    c = (v.l1 + c) >> 51
    c = (v.l2 + c) >> 51
    c = (v.l3 + c) >> 51
    c = (v.l4 + c) >> 51
    v.l0 += 19 * c
    v.l1 += v.l0 >> 51
    v.l0 = v.l0 & MASK_LOW51_BITS
    v.l2 += v.l1 >> 51
    v.l1 = v.l1 & MASK_LOW51_BITS
    v.l3 += v.l2 >> 51
    v.l2 = v.l2 & MASK_LOW51_BITS
    v.l4 += v.l3 >> 51
    v.l3 = v.l3 & MASK_LOW51_BITS
    v.l4 = v.l4 & MASK_LOW51_BITS
    return v
}

// Element.add sets v = a + b, and returns v.
export function (mutable v: &Element).add(a: &Element, b: &Element) -> &Element {
    v.l0 = a.l0 + b.l0
    v.l1 = a.l1 + b.l1
    v.l2 = a.l2 + b.l2
    v.l3 = a.l3 + b.l3
    v.l4 = a.l4 + b.l4
    return v.carry_propagate()
}

// Element.subtract sets v = a - b, and returns v.
export function (mutable v: &Element).subtract(a: &Element, b: &Element) -> &Element {
    v.l0 = a.l0 + 0xFFFFFFFFFFFDA - b.l0
    v.l1 = a.l1 + 0xFFFFFFFFFFFFE - b.l1
    v.l2 = a.l2 + 0xFFFFFFFFFFFFE - b.l2
    v.l3 = a.l3 + 0xFFFFFFFFFFFFE - b.l3
    v.l4 = a.l4 + 0xFFFFFFFFFFFFE - b.l4
    return v.carry_propagate()
}

// Element.negate sets v = -a, and returns v.
export function (mutable v: &Element).negate(a: &Element) -> &Element {
    return v.subtract(fe_zero, a)
}

// Element.invert sets v = 1/z mod p, and returns v.
// If z == 0, Invert returns v = 0.
export function (mutable v: &Element).invert(z: &Element) -> &Element {
    let mutable z11 = Element {}
    let mutable t0 = Element {}
    let mutable t1 = Element {}
    let mutable t2 = Element {}
    let mutable t = Element {}
    t1.square(z)
    t.square(&t1)
    t.square(&t)
    t2.multiply(&t, z)
    z11.multiply(&t2, &t1)
    t.square(&z11)
    t0.multiply(&t, &t2)
    t.square_n(&t0, 5)
    t2.multiply(&t, &t0)
    t.square_n(&t2, 5)
    t0.multiply(&t, &t0)
    t.square_n(&t0, 15)
    t1.multiply(&t, &t0)
    t.square_n(&t1, 30)
    t0.multiply(&t, &t1)
    t.square_n(&t0, 60)
    t1.multiply(&t, &t0)
    t.square_n(&t1, 120)
    t.multiply(&t, &t1)
    t.square_n(&t, 10)
    t.multiply(&t, &t2)
    t.square_n(&t, 5)
    return v.multiply(&t, &z11)
}

// Element.set sets v = a, and returns v.
export function (mutable v: &Element).set(a: &Element) -> &Element {
    *v = *a
    return v
}

// Element.set_bytes sets v to x, where x is a 32-byte little-endian encoding. If x is
// not of the right length, SetBytes returns nil and an error, and the
// receiver is unchanged.
// Consistent with RFC 7748, the most significant bit (the high bit of the
// last byte) is ignored, and non-canonical values (2^255-19 through 2^255-1)
// are accepted. Note that this is laxer than specified by RFC 8032, but
// consistent with most Ed25519 implementations.
export function (mutable v: &Element).set_bytes(x: [byte]) -> (&Element, Error) {
    if x.length() != 32 {
        return (nil, errors::new("edwards25519: invalid field element input size"))
    }
    v.l0 = byteorder::le_uint64(x[0..<8])
    v.l0 &= MASK_LOW51_BITS
    v.l1 = byteorder::le_uint64(x[6..<14]) >> 3
    v.l1 &= MASK_LOW51_BITS
    v.l2 = byteorder::le_uint64(x[12..<20]) >> 6
    v.l2 &= MASK_LOW51_BITS
    v.l3 = byteorder::le_uint64(x[19..<27]) >> 1
    v.l3 &= MASK_LOW51_BITS
    v.l4 = byteorder::le_uint64(x[24..<32]) >> 12
    v.l4 &= MASK_LOW51_BITS
    return (v, nil)
}

// Element.bytes returns the canonical 32-byte little-endian encoding of v.
export function (mutable v: &Element).bytes() -> [byte] {
    let mutable out: [byte; 32] = ([byte; 32])::zero()
    return v.bytes_inner(&out)
}

function (v: &Element).bytes_inner(out: &[byte; 32]) -> [byte] {
    let mutable t = *v
    t.reduce()
    let u0 = (t.l1 << 51) | t.l0
    let u1 = (t.l2 << (102 - 64)) | (t.l1 >> (64 - 51))
    let u2 = (t.l3 << (153 - 128)) | (t.l2 >> (128 - 102))
    let u3 = (t.l4 << (204 - 192)) | (t.l3 >> (192 - 153))
    byteorder::le_put_uint64(out[0 * 8..], u0)
    byteorder::le_put_uint64(out[1 * 8..], u1)
    byteorder::le_put_uint64(out[2 * 8..], u2)
    byteorder::le_put_uint64(out[3 * 8..], u3)
    return out[..]
}

// Element.equal returns 1 if v and u are equal, and 0 otherwise.
export function (mutable v: &Element).equal(mutable u: &Element) -> integer {
    let sa = u.bytes()
    let sv = v.bytes()
    return subtle::constant_time_compare(sa, sv)
}

//go:linkname mask64_bits crypto/internal/fips140/edwards25519/field.mask64Bits
// mask64_bits returns 0xffffffff if cond is 1, and 0 otherwise.
function mask64_bits(cond: integer) -> uint64 {
    return ~((cond as uint64) - 1)
}

// Element.select sets v to a if cond == 1, and to b if cond == 0.
export function (mutable v: &Element).select(a: &Element, b: &Element, cond: integer) -> &Element {
    let m = mask64_bits(cond)
    v.l0 = (m & a.l0) | (~m & b.l0)
    v.l1 = (m & a.l1) | (~m & b.l1)
    v.l2 = (m & a.l2) | (~m & b.l2)
    v.l3 = (m & a.l3) | (~m & b.l3)
    v.l4 = (m & a.l4) | (~m & b.l4)
    return v
}

// Element.swap swaps v and u if cond == 1 or leaves them unchanged if cond == 0, and returns v.
export function (mutable v: &Element).swap(mutable u: &Element, cond: integer) {
    let m = mask64_bits(cond)
    let mutable t = m & (v.l0 ^ u.l0)
    v.l0 ^= t
    u.l0 ^= t
    t = m & (v.l1 ^ u.l1)
    v.l1 ^= t
    u.l1 ^= t
    t = m & (v.l2 ^ u.l2)
    v.l2 ^= t
    u.l2 ^= t
    t = m & (v.l3 ^ u.l3)
    v.l3 ^= t
    u.l3 ^= t
    t = m & (v.l4 ^ u.l4)
    v.l4 ^= t
    u.l4 ^= t
}

// Element.is_negative returns 1 if v is negative, and 0 otherwise.
export function (mutable v: &Element).is_negative() -> integer {
    return (v.bytes()[0] & 1) as integer
}

// Element.absolute sets v to |u|, and returns v.
export function (mutable v: &Element).absolute(mutable u: &Element) -> &Element {
    return v.select((&Element {}).negate(u), u, u.is_negative())
}

// Element.multiply sets v = x * y, and returns v.
export function (v: &Element).multiply(x: &Element, y: &Element) -> &Element {
    fe_mul(v, x, y)
    return v
}

// Element.square sets v = x * x, and returns v.
export function (v: &Element).square(x: &Element) -> &Element {
    fe_square(v, x)
    return v
}

// Element.square_n sets v = x^(2^n), and returns v. n must be positive.
export function (v: &Element).square_n(x: &Element, n: integer) -> &Element {
    fe_square_n(v, x, n)
    return v
}

// Element.mult32 sets v = x * y, and returns v.
export function (mutable v: &Element).mult32(x: &Element, y: uint32) -> &Element {
    let (x0lo, x0hi) = mul51(x.l0, y)
    let (x1lo, x1hi) = mul51(x.l1, y)
    let (x2lo, x2hi) = mul51(x.l2, y)
    let (x3lo, x3hi) = mul51(x.l3, y)
    let (x4lo, x4hi) = mul51(x.l4, y)
    v.l0 = x0lo + 19 * x4hi
    v.l1 = x1lo + x0hi
    v.l2 = x2lo + x1hi
    v.l3 = x3lo + x2hi
    v.l4 = x4lo + x3hi
    return v
}

// mul51 returns lo + hi * 2⁵¹ = a * b.
function mul51(a: uint64, b: uint32) -> (uint64, uint64) {
    let mutable lo: uint64 = 0
    let mutable hi: uint64 = 0
    let (mh, ml) = bits::mul64(a, b as uint64)
    lo = ml & MASK_LOW51_BITS
    hi = (mh << 13) | (ml >> 51)
    return (lo, hi)
}

// Element.pow22523 set v = x^((p-5)/8), and returns v. (p-5)/8 is 2^252-3.
export function (mutable v: &Element).pow22523(x: &Element) -> &Element {
    let mutable t0 = Element {}
    let mutable t1 = Element {}
    let mutable t2 = Element {}
    t0.square(x)
    t1.multiply(x, &t0)
    t0.square(&t1)
    t0.square(&t0)
    t0.multiply(&t1, &t0)
    t0.square(&t0)
    t0.multiply(x, &t0)
    t1.square_n(&t0, 5)
    t1.multiply(&t1, &t0)
    t2.square_n(&t1, 5)
    t0.multiply(&t2, &t0)
    t2.square_n(&t0, 15)
    t2.multiply(&t2, &t0)
    t0.square_n(&t2, 30)
    t0.multiply(&t0, &t2)
    t2.square_n(&t0, 60)
    t2.multiply(&t2, &t0)
    t0.square_n(&t2, 120)
    t0.multiply(&t0, &t2)
    t0.square_n(&t0, 10)
    t0.multiply(&t0, &t1)
    t0.square_n(&t0, 2)
    return v.multiply(&t0, x)
}

//go:linkname sqrt_m1 crypto/internal/fips140/edwards25519/field.sqrtM1
// sqrt_m1 is 2^((p-1)/4), which squared is equal to -1 by Euler's Criterion.
let sqrt_m1 = &Element { l0: 1718705420411056, l1: 234908883556509, l2: 2233514472574048, l3: 2117202627021982, l4: 765476049583133 }

// Element.sqrt_ratio sets r to the non-negative square root of the ratio of u and v.
// If u/v is square, SqrtRatio returns r and 1. If u/v is not square, SqrtRatio
// sets r according to Section 4.3 of draft-irtf-cfrg-ristretto255-decaf448-00,
// and returns r and 0.
export function (mutable r: &Element).sqrt_ratio(u: &Element, v: &Element) -> (&Element, integer) {
    let mutable t0 = &Element {}
    let v2 = (&Element {}).square(v)
    let uv3 = (&Element {}).multiply(u, t0.multiply(v2, v))
    let uv7 = (&Element {}).multiply(uv3, t0.square(v2))
    let mutable rr = (&Element {}).multiply(uv3, t0.pow22523(uv7))
    let mutable check = (&Element {}).multiply(v, t0.square(rr))
    let u_neg = (&Element {}).negate(u)
    let correct_sign_sqrt = check.equal(u)
    let flipped_sign_sqrt = check.equal(u_neg)
    let flipped_sign_sqrt_i = check.equal(t0.multiply(u_neg, sqrt_m1))
    let r_prime = (&Element {}).multiply(rr, sqrt_m1)
    rr.select(r_prime, rr, flipped_sign_sqrt | flipped_sign_sqrt_i)
    r.absolute(rr)
    return (r, correct_sign_sqrt | flipped_sign_sqrt)
}
