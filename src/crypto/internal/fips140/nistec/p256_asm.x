// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file contains the Go wrapper for the constant-time, 64-bit assembly
// implementation of P256. The optimizations performed here are described in
// detail in:
// S.Gueron and V.Krasnov, "Fast prime field elliptic-curve cryptography with
//                          256-bit primes"
// https://link.springer.com/article/10.1007%2Fs13389-014-0090-x
// https://eprint.iacr.org/2013/816.pdf
//go:build (amd64 || arm64 || ppc64le || s390x) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/p256_asm.go
module nistec

import crypto.internal.fips140deps.byteorder
import errors
import math.bits
import runtime
import unsafe

// P256Element is a P-256 base field element in [0, P-1] in the Montgomery
// domain (with R 2²⁵⁶) as four limbs in little-endian order value.
type P256Element = [uint64; 4]

//go:linkname p256_one crypto/internal/fips140/nistec.p256One
// p256_one is one in the Montgomery domain.
let p256_one = P256Element { 0x0000000000000001, 0xffffffff00000000, 0xffffffffffffffff, 0x00000000fffffffe }

//go:linkname p256_zero crypto/internal/fips140/nistec.p256Zero
let mutable p256_zero = P256Element::zero()

//go:linkname p256_p crypto/internal/fips140/nistec.p256P
// p256_p is 2²⁵⁶ - 2²²⁴ + 2¹⁹² + 2⁹⁶ - 1 in the Montgomery domain.
let p256_p = P256Element { 0xffffffffffffffff, 0x00000000ffffffff, 0x0000000000000000, 0xffffffff00000001 }

// P256Point is a P-256 point. The zero value should not be assumed to be valid
// (although it is in this implementation).
export struct P256Point {
    x: P256Element,
    y: P256Element,
    z: P256Element,
}

//go:linkname new_p256_point crypto/internal/fips140/nistec.NewP256Point
// new_p256_point returns a new P256Point representing the point at infinity.
export function new_p256_point() -> &P256Point {
    return &P256Point { x: p256_one, y: p256_one, z: p256_zero }
}

// P256Point.set_generator sets p to the canonical generator and returns p.
export function (mutable p: &P256Point).set_generator() -> &P256Point {
    p.x = P256Element { 0x79e730d418a9143c, 0x75ba95fc5fedb601, 0x79fb732b77622510, 0x18905f76a53755c6 }
    p.y = P256Element { 0xddf25357ce95560a, 0x8b4ab8e4ba19e45c, 0xd2e88688dd21f325, 0x8571ff1825885d85 }
    p.z = p256_one
    return p
}

// P256Point.set sets p = q and returns p.
export function (mutable p: &P256Point).set(q: &P256Point) -> &P256Point {
    (p.x, p.y, p.z) = (q.x, q.y, q.z)
    return p
}

const P256_ELEMENT_LENGTH = 32

const P256_UNCOMPRESSED_LENGTH = 1 + 2 * P256_ELEMENT_LENGTH

const P256_COMPRESSED_LENGTH = 1 + P256_ELEMENT_LENGTH

// P256Point.set_bytes sets p to the compressed, uncompressed, or infinity value encoded in
// b, as specified in SEC 1, Version 2.0, Section 2.3.4. If the point is not on
// the curve, it returns nil and an error, and the receiver is unchanged.
// Otherwise, it returns p.
export function (mutable p: &P256Point).set_bytes(b: [byte]) -> (&P256Point, Error) {
    let mutable rr = P256Element { 0x0000000000000003, 0xfffffffbffffffff, 0xfffffffffffffffe, 0x00000004fffffffd }
    when {
        b.length() == 1 and b[0] == 0 => {
            return (p.set(new_p256_point()), nil)
        }
        b.length() == P256_UNCOMPRESSED_LENGTH and b[0] == 4 => {
            let mutable r = P256Point {}
            p256_big_to_little(&r.x, b[1..<33] as &[byte; 32])
            p256_big_to_little(&r.y, b[33..<65] as &[byte; 32])
            if p256_less_than_p(&r.x) == 0 or p256_less_than_p(&r.y) == 0 {
                return (nil, errors::new("invalid P256 element encoding"))
            }
            p256_mul(&r.x, &r.x, &rr)
            p256_mul(&r.y, &r.y, &rr)
            {
                let err = p256_check_on_curve(&r.x, &r.y)
                if err != nil {
                    return (nil, err)
                }
            }
            r.z = p256_one
            return (p.set(&r), nil)
        }
        b.length() == P256_COMPRESSED_LENGTH and (b[0] == 2 or b[0] == 3) => {
            let mutable r = P256Point {}
            p256_big_to_little(&r.x, b[1..<33] as &[byte; 32])
            if p256_less_than_p(&r.x) == 0 {
                return (nil, errors::new("invalid P256 element encoding"))
            }
            p256_mul(&r.x, &r.x, &rr)
            p256_polynomial(&r.y, &r.x)
            if not p256_sqrt(&r.y, &r.y) {
                return (nil, errors::new("invalid P256 compressed point encoding"))
            }
            let yy = &P256Element::zero()
            p256_from_mont(yy, &r.y)
            let cond = ((yy[0] & 1) as integer) ^ ((b[0] & 1) as integer)
            p256_neg_cond(&r.y, cond)
            r.z = p256_one
            return (p.set(&r), nil)
        }
        _ => {
            return (nil, errors::new("invalid P256 point encoding"))
        }
    }
}

//go:linkname p256_polynomial crypto/internal/fips140/nistec.p256Polynomial
// p256_polynomial sets y2 to x³ - 3x + b, and returns y2.
function p256_polynomial(mutable y2: &P256Element, x: &P256Element) -> &P256Element {
    let x3 = &P256Element::zero()
    p256_sqr(x3, x, 1)
    p256_mul(x3, x3, x)
    let three_x = &P256Element::zero()
    p256_add(three_x, x, x)
    p256_add(three_x, three_x, x)
    p256_neg_cond(three_x, 1)
    let p256_b = &P256Element { 0xd89cdf6229c4bddf, 0xacf005cd78843090, 0xe5a220abf7212ed6, 0xdc30061d04874834 }
    p256_add(x3, x3, three_x)
    p256_add(x3, x3, p256_b)
    *y2 = *x3
    return y2
}

//go:linkname p256_check_on_curve crypto/internal/fips140/nistec.p256CheckOnCurve
function p256_check_on_curve(x: &P256Element, y: &P256Element) -> Error {
    let rhs = p256_polynomial(&P256Element::zero(), x)
    let lhs = &P256Element::zero()
    p256_sqr(lhs, y, 1)
    if p256_equal(lhs, rhs) != 1 {
        return errors::new("P256 point not on curve")
    }
    return nil
}

//go:linkname p256_less_than_p crypto/internal/fips140/nistec.p256LessThanP
// p256_less_than_p returns 1 if x < p, and 0 otherwise. Note that a p256Element is
// not allowed to be equal to or greater than p, so if this function returns 0
// then x is invalid.
function p256_less_than_p(x: &P256Element) -> integer {
    let mutable b: uint64 = 0
    (_, b) = bits::sub64(x[0], p256_p[0], b)
    (_, b) = bits::sub64(x[1], p256_p[1], b)
    (_, b) = bits::sub64(x[2], p256_p[2], b)
    (_, b) = bits::sub64(x[3], p256_p[3], b)
    return b as integer
}

//go:linkname p256_big_to_little crypto/internal/fips140/nistec.p256BigToLittle
function p256_big_to_little(l: &P256Element, b: &[byte; 32]) {
    bytes_to_limbs(l as &[uint64; 4], b)
}

//go:linkname bytes_to_limbs crypto/internal/fips140/nistec.bytesToLimbs
function bytes_to_limbs(mutable l: &[uint64; 4], b: &[byte; 32]) {
    l[0] = byteorder::be_uint64(b[24..])
    l[1] = byteorder::be_uint64(b[16..])
    l[2] = byteorder::be_uint64(b[8..])
    l[3] = byteorder::be_uint64(b[..])
}

//go:linkname p256_little_to_big crypto/internal/fips140/nistec.p256LittleToBig
function p256_little_to_big(b: &[byte; 32], l: &P256Element) {
    limbs_to_bytes(b, l as &[uint64; 4])
}

//go:linkname limbs_to_bytes crypto/internal/fips140/nistec.limbsToBytes
function limbs_to_bytes(b: &[byte; 32], l: &[uint64; 4]) {
    byteorder::be_put_uint64(b[24..], l[0])
    byteorder::be_put_uint64(b[16..], l[1])
    byteorder::be_put_uint64(b[8..], l[2])
    byteorder::be_put_uint64(b[..], l[3])
}

//go:linkname p256_add crypto/internal/fips140/nistec.p256Add
// p256_add sets res = x + y.
function p256_add(mutable res: &P256Element, x: &P256Element, y: &P256Element) {
    let mutable c: uint64 = 0
    let mutable b: uint64 = 0
    let mutable t1 = ([uint64])::with_length(4)
    (t1[0], c) = bits::add64(x[0], y[0], 0)
    (t1[1], c) = bits::add64(x[1], y[1], c)
    (t1[2], c) = bits::add64(x[2], y[2], c)
    (t1[3], c) = bits::add64(x[3], y[3], c)
    let mutable t2 = ([uint64])::with_length(4)
    (t2[0], b) = bits::sub64(t1[0], p256_p[0], 0)
    (t2[1], b) = bits::sub64(t1[1], p256_p[1], b)
    (t2[2], b) = bits::sub64(t1[2], p256_p[2], b)
    (t2[3], b) = bits::sub64(t1[3], p256_p[3], b)
    let t2_mask = (c ^ b) - 1
    res[0] = (t1[0] & ~t2_mask) | (t2[0] & t2_mask)
    res[1] = (t1[1] & ~t2_mask) | (t2[1] & t2_mask)
    res[2] = (t1[2] & ~t2_mask) | (t2[2] & t2_mask)
    res[3] = (t1[3] & ~t2_mask) | (t2[3] & t2_mask)
}

//go:linkname p256_sqrt crypto/internal/fips140/nistec.p256Sqrt
// p256_sqrt sets e to a square root of x. If x is not a square, p256Sqrt returns
// false and e is unchanged. e and x can overlap.
function p256_sqrt(mutable e: &P256Element, x: &P256Element) -> boolean {
    let t0 = &P256Element::zero()
    let t1 = &P256Element::zero()
    p256_sqr(t0, x, 1)
    p256_mul(t0, x, t0)
    p256_sqr(t1, t0, 2)
    p256_mul(t0, t0, t1)
    p256_sqr(t1, t0, 4)
    p256_mul(t0, t0, t1)
    p256_sqr(t1, t0, 8)
    p256_mul(t0, t0, t1)
    p256_sqr(t1, t0, 16)
    p256_mul(t0, t0, t1)
    p256_sqr(t0, t0, 32)
    p256_mul(t0, x, t0)
    p256_sqr(t0, t0, 96)
    p256_mul(t0, x, t0)
    p256_sqr(t0, t0, 94)
    p256_sqr(t1, t0, 1)
    if p256_equal(t1, x) != 1 {
        return false
    }
    *e = *t0
    return true
}

//go:linkname p256_mul crypto/internal/fips140/nistec.p256Mul
// Montgomery multiplication. Sets res = in1 * in2 * R⁻¹ mod p.
//go:noescape
extern function p256_mul(res: &P256Element, in1: &P256Element, in2: &P256Element)

//go:linkname p256_sqr crypto/internal/fips140/nistec.p256Sqr
// Montgomery square, repeated n times (n >= 1).
//go:noescape
extern function p256_sqr(res: &P256Element, in: &P256Element, n: integer)

//go:linkname p256_from_mont crypto/internal/fips140/nistec.p256FromMont
// Montgomery multiplication by R⁻¹, or 1 outside the domain, as R⁻¹×R = 1.
// Sets res = in * R⁻¹, bringing res out of the Montgomery domain.
//go:noescape
extern function p256_from_mont(res: &P256Element, in: &P256Element)

//go:linkname p256_neg_cond crypto/internal/fips140/nistec.p256NegCond
// If cond is not 0, sets val = -val mod p.
//go:noescape
extern function p256_neg_cond(val: &P256Element, cond: integer)

//go:linkname p256_mov_cond crypto/internal/fips140/nistec.p256MovCond
// If cond is 0, sets res = b, otherwise sets res = a.
//go:noescape
extern function p256_mov_cond(res: &P256Point, a: &P256Point, b: &P256Point, cond: integer)

// P256Table is a table of the first 16 multiples of a point. Points are stored
// at an index offset of -1 so [8]P is at index 7, P is at 0, and [16]P is at 15.
// [0]P is the point at infinity and it's not stored.
type P256Table = [P256Point; 16]

//go:linkname p256_select crypto/internal/fips140/nistec.p256Select
// p256_select sets res to the point at index idx in the table.
// idx must be in [0, 15]. It executes in constant time.
//go:noescape
extern function p256_select(res: &P256Point, table: &P256Table, idx: integer)

// P256AffinePoint is a point in affine coordinates (x, y). x and y are still
// Montgomery domain elements. The point can't be the point at infinity.
struct P256AffinePoint {
    x: P256Element,
    y: P256Element,
}

// P256AffineTable is a table of the first 32 multiples of a point. Points are
// stored at an index offset of -1 like in p256Table, and [0]P is not stored.
type P256AffineTable = [P256AffinePoint; 32]

//go:linkname p256_precomputed crypto/internal/fips140/nistec.p256Precomputed
// p256_precomputed is a series of precomputed multiples of G, the canonical
// generator. The first p256AffineTable contains multiples of G. The second one
// multiples of [2⁶]G, the third one of [2¹²]G, and so on, where each successive
// table is the previous table doubled six times. Six is the width of the
// sliding window used in p256ScalarBaseMult, and having each table already
// pre-doubled lets us avoid the doublings between windows entirely. This table
// aliases into p256PrecomputedEmbed.
let mutable p256_precomputed: &[P256AffineTable; 43]

function init() {
    let mutable p256_precomputed_ptr = (&p256_precomputed_embed) as unsafe::Pointer
    if runtime::GOARCH == "s390x" {
        let mutable new_table: [uint64; 43 * 32 * 2 * 4] = ([uint64; 11008])::zero()
        for (i, x) in p256_precomputed_ptr as &[[byte; 8]; 43 * 32 * 2 * 4] {
            new_table[i] = byteorder::le_uint64(x[..])
        }
        p256_precomputed_ptr = (&new_table) as unsafe::Pointer
    }
    p256_precomputed = p256_precomputed_ptr as &[P256AffineTable; 43]
}

//go:linkname p256_select_affine crypto/internal/fips140/nistec.p256SelectAffine
// p256_select_affine sets res to the point at index idx in the table.
// idx must be in [0, 31]. It executes in constant time.
//go:noescape
extern function p256_select_affine(res: &P256AffinePoint, table: &P256AffineTable, idx: integer)

//go:linkname p256_point_add_affine_asm crypto/internal/fips140/nistec.p256PointAddAffineAsm
// Point addition with an affine point and constant time conditions.
// If zero is 0, sets res = in2. If sel is 0, sets res = in1.
// If sign is not 0, sets res = in1 + -in2. Otherwise, sets res = in1 + in2
//go:noescape
extern function p256_point_add_affine_asm(res: &P256Point, in1: &P256Point, in2: &P256AffinePoint, sign: integer, sel: integer, zero: integer)

//go:linkname p256_point_add_asm crypto/internal/fips140/nistec.p256PointAddAsm
// Point addition. Sets res = in1 + in2. Returns one if the two input points
// were equal and zero otherwise. If in1 or in2 are the point at infinity, res
// and the return value are undefined.
//go:noescape
extern function p256_point_add_asm(res: &P256Point, in1: &P256Point, in2: &P256Point) -> integer

//go:linkname p256_point_double_asm crypto/internal/fips140/nistec.p256PointDoubleAsm
// Point doubling. Sets res = in + in. in can be the point at infinity.
//go:noescape
extern function p256_point_double_asm(res: &P256Point, in: &P256Point)

// P256OrdElement is a P-256 scalar field element in [0, ord(G)-1]
// as four uint64 limbs in little-endian order.
type P256OrdElement = [uint64; 4]

//go:linkname p256_ord_reduce crypto/internal/fips140/nistec.p256OrdReduce
// p256_ord_reduce ensures s is in the range [0, ord(G)-1].
function p256_ord_reduce(mutable s: &P256OrdElement) {
    let (t0, mutable b) = bits::sub64(s[0], 0xf3b9cac2fc632551, 0)
    let mutable t1: uint64 = 0
    (t1, b) = bits::sub64(s[1], 0xbce6faada7179e84, b)
    let mutable t2: uint64 = 0
    (t2, b) = bits::sub64(s[2], 0xffffffffffffffff, b)
    let mutable t3: uint64 = 0
    (t3, b) = bits::sub64(s[3], 0xffffffff00000000, b)
    let t_mask = b - 1
    s[0] ^= (t0 ^ s[0]) & t_mask
    s[1] ^= (t1 ^ s[1]) & t_mask
    s[2] ^= (t2 ^ s[2]) & t_mask
    s[3] ^= (t3 ^ s[3]) & t_mask
}

//go:linkname p256_ord_little_to_big crypto/internal/fips140/nistec.p256OrdLittleToBig
function p256_ord_little_to_big(b: &[byte; 32], l: &P256OrdElement) {
    limbs_to_bytes(b, l as &[uint64; 4])
}

//go:linkname p256_ord_big_to_little crypto/internal/fips140/nistec.p256OrdBigToLittle
function p256_ord_big_to_little(l: &P256OrdElement, b: &[byte; 32]) {
    bytes_to_limbs(l as &[uint64; 4], b)
}

// P256Point.add sets q = p1 + p2, and returns q. The points may overlap.
export function (mutable q: &P256Point).add(mutable r1: &P256Point, mutable r2: &P256Point) -> &P256Point {
    let mutable sum = P256Point {}
    let mutable double = P256Point {}
    let r1_is_infinity = r1.is_infinity()
    let r2_is_infinity = r2.is_infinity()
    let points_equal = p256_point_add_asm(&sum, r1, r2)
    p256_point_double_asm(&double, r1)
    p256_mov_cond(&sum, &double, &sum, points_equal)
    p256_mov_cond(&sum, r1, &sum, r2_is_infinity)
    p256_mov_cond(&sum, r2, &sum, r1_is_infinity)
    return q.set(&sum)
}

// P256Point.double sets q = p + p, and returns q. The points may overlap.
export function (mutable q: &P256Point).double(p: &P256Point) -> &P256Point {
    let mutable double = P256Point {}
    p256_point_double_asm(&double, p)
    return q.set(&double)
}

// P256Point.scalar_base_mult sets r = scalar * generator, where scalar is a 32-byte big
// endian value, and returns r. If scalar is not 32 bytes long, ScalarBaseMult
// returns an error and the receiver is unchanged.
export function (mutable r: &P256Point).scalar_base_mult(scalar: [byte]) -> (&P256Point, Error) {
    if scalar.length() != 32 {
        return (nil, errors::new("invalid scalar length"))
    }
    let scalar_reversed = &P256OrdElement::zero()
    p256_ord_big_to_little(scalar_reversed, scalar as &[byte; 32])
    p256_ord_reduce(scalar_reversed)
    r.p256_base_mult(scalar_reversed)
    return (r, nil)
}

// P256Point.scalar_mult sets r = scalar * q, where scalar is a 32-byte big endian value,
// and returns r. If scalar is not 32 bytes long, ScalarBaseMult returns an
// error and the receiver is unchanged.
export function (mutable r: &P256Point).scalar_mult(q: &P256Point, scalar: [byte]) -> (&P256Point, Error) {
    if scalar.length() != 32 {
        return (nil, errors::new("invalid scalar length"))
    }
    let scalar_reversed = &P256OrdElement::zero()
    p256_ord_big_to_little(scalar_reversed, scalar as &[byte; 32])
    p256_ord_reduce(scalar_reversed)
    r.set(q).p256_scalar_mult(scalar_reversed)
    return (r, nil)
}

//go:linkname uint64_is_zero crypto/internal/fips140/nistec.uint64IsZero
// uint64_is_zero returns 1 if x is zero and zero otherwise.
function uint64_is_zero(mutable x: uint64) -> integer {
    x = ~x
    x &= x >> 32
    x &= x >> 16
    x &= x >> 8
    x &= x >> 4
    x &= x >> 2
    x &= x >> 1
    return (x & 1) as integer
}

//go:linkname p256_equal crypto/internal/fips140/nistec.p256Equal
// p256_equal returns 1 if a and b are equal and 0 otherwise.
function p256_equal(a: &P256Element, b: &P256Element) -> integer {
    let mutable acc: uint64 = 0
    for i in 0..<a.length() {
        acc |= a[i] ^ b[i]
    }
    return uint64_is_zero(acc)
}

// P256Point.is_infinity returns 1 if p is the point at infinity and 0 otherwise.
function (mutable p: &P256Point).is_infinity() -> integer {
    return p256_equal(&p.z, &p256_zero)
}

// P256Point.bytes returns the uncompressed or infinity encoding of p, as specified in
// SEC 1, Version 2.0, Section 2.3.3. Note that the encoding of the point at
// infinity is shorter than all other encodings.
export function (mutable p: &P256Point).bytes() -> [byte] {
    let mutable out: [byte; P256_UNCOMPRESSED_LENGTH] = ([byte; 65])::zero()
    return p.bytes_inner(&out)
}

function (mutable p: &P256Point).bytes_inner(mutable out: &[byte; P256_UNCOMPRESSED_LENGTH]) -> [byte] {
    if p.is_infinity() == 1 {
        return out[..<0].appending(0)
    }
    let x = &P256Element::zero()
    let y = &P256Element::zero()
    p.affine_from_mont(x, y)
    out[0] = 4
    p256_little_to_big(out[1..<33] as &[byte; 32], x)
    p256_little_to_big(out[33..<65] as &[byte; 32], y)
    return out[..]
}

// P256Point.affine_from_mont sets (x, y) to the affine coordinates of p, converted out of the
// Montgomery domain.
function (mutable p: &P256Point).affine_from_mont(x: &P256Element, y: &P256Element) {
    p256_inverse(y, &p.z)
    p256_sqr(x, y, 1)
    p256_mul(y, y, x)
    p256_mul(x, &p.x, x)
    p256_mul(y, &p.y, y)
    p256_from_mont(x, x)
    p256_from_mont(y, y)
}

// P256Point.bytes_x returns the encoding of the x-coordinate of p, as specified in SEC 1,
// Version 2.0, Section 2.3.5, or an error if p is the point at infinity.
export function (mutable p: &P256Point).bytes_x() -> ([byte], Error) {
    let mutable out: [byte; P256_ELEMENT_LENGTH] = ([byte; 32])::zero()
    return p.bytes_x_inner(&out)
}

function (mutable p: &P256Point).bytes_x_inner(out: &[byte; P256_ELEMENT_LENGTH]) -> ([byte], Error) {
    if p.is_infinity() == 1 {
        return (nil, errors::new("P256 point is the point at infinity"))
    }
    let x = &P256Element::zero()
    p256_inverse(x, &p.z)
    p256_sqr(x, x, 1)
    p256_mul(x, &p.x, x)
    p256_from_mont(x, x)
    p256_little_to_big(out[..] as &[byte; 32], x)
    return (out[..], nil)
}

// P256Point.bytes_compressed returns the compressed or infinity encoding of p, as
// specified in SEC 1, Version 2.0, Section 2.3.3. Note that the encoding of the
// point at infinity is shorter than all other encodings.
export function (mutable p: &P256Point).bytes_compressed() -> [byte] {
    let mutable out: [byte; P256_COMPRESSED_LENGTH] = ([byte; 33])::zero()
    return p.bytes_compressed_inner(&out)
}

function (mutable p: &P256Point).bytes_compressed_inner(mutable out: &[byte; P256_COMPRESSED_LENGTH]) -> [byte] {
    if p.is_infinity() == 1 {
        return out[..<0].appending(0)
    }
    let x = &P256Element::zero()
    let y = &P256Element::zero()
    p.affine_from_mont(x, y)
    out[0] = 2 | ((y[0] & 1) as byte)
    p256_little_to_big(out[1..<33] as &[byte; 32], x)
    return out[..]
}

// P256Point.select sets q to p1 if cond == 1, and to p2 if cond == 0.
export function (q: &P256Point).select(p1: &P256Point, p2: &P256Point, cond: integer) -> &P256Point {
    p256_mov_cond(q, p1, p2, cond)
    return q
}

//go:linkname p256_inverse crypto/internal/fips140/nistec.p256Inverse
// p256_inverse sets out to in⁻¹ mod p. If in is zero, out will be zero.
function p256_inverse(out: &P256Element, in: &P256Element) {
    let z = &P256Element::zero()
    let t0 = &P256Element::zero()
    let t1 = &P256Element::zero()
    p256_sqr(z, in, 1)
    p256_mul(z, in, z)
    p256_sqr(z, z, 1)
    p256_mul(z, in, z)
    p256_sqr(t0, z, 3)
    p256_mul(t0, z, t0)
    p256_sqr(t1, t0, 6)
    p256_mul(t0, t0, t1)
    p256_sqr(t0, t0, 3)
    p256_mul(z, z, t0)
    p256_sqr(t0, z, 1)
    p256_mul(t0, in, t0)
    p256_sqr(t1, t0, 16)
    p256_mul(t0, t0, t1)
    p256_sqr(t0, t0, 15)
    p256_mul(z, z, t0)
    p256_sqr(t0, t0, 17)
    p256_mul(t0, in, t0)
    p256_sqr(t0, t0, 143)
    p256_mul(t0, z, t0)
    p256_sqr(t0, t0, 47)
    p256_mul(z, z, t0)
    p256_sqr(z, z, 2)
    p256_mul(out, in, z)
}

//go:linkname booth_w5 crypto/internal/fips140/nistec.boothW5
function booth_w5(in: uint) -> (integer, integer) {
    let s: uint = ~((in >> 5) - 1)
    let mutable d: uint = (1 << 6) - in - 1
    d = (d & s) | (in & ~s)
    d = (d >> 1) + (d & 1)
    return (d as integer, (s & 1) as integer)
}

//go:linkname booth_w6 crypto/internal/fips140/nistec.boothW6
function booth_w6(in: uint) -> (integer, integer) {
    let s: uint = ~((in >> 6) - 1)
    let mutable d: uint = (1 << 7) - in - 1
    d = (d & s) | (in & ~s)
    d = (d >> 1) + (d & 1)
    return (d as integer, (s & 1) as integer)
}

function (mutable p: &P256Point).p256_base_mult(scalar: &P256OrdElement) {
    let mutable t0 = P256AffinePoint {}
    let mutable wvalue = (scalar[0] << 1) & 0x7f
    let (mutable sel, mutable sign) = booth_w6(wvalue as uint)
    p256_select_affine(&t0, &p256_precomputed[0], sel)
    (p.x, p.y, p.z) = (t0.x, t0.y, p256_one)
    p256_neg_cond(&p.y, sign)
    let mutable index = 5 as uint
    let mutable zero = sel
    {
        let mutable i = 1
        while i < 43 {
            if index < 192 {
                wvalue = ((scalar[index / 64] >> (index % 64)) + (scalar[index / 64 + 1] << (64 - index % 64))) & 0x7f
            } else {
                wvalue = (scalar[index / 64] >> (index % 64)) & 0x7f
            }
            index += 6
            (sel, sign) = booth_w6(wvalue as uint)
            p256_select_affine(&t0, &p256_precomputed[i], sel)
            p256_point_add_affine_asm(p, p, &t0, sign, sel, zero)
            zero |= sel
            i += 1
        }
    }
    p256_mov_cond(p, p, new_p256_point(), zero)
}

function (p: &P256Point).p256_scalar_mult(scalar: &P256OrdElement) {
    let mutable precomp: P256Table = P256Table::zero()
    let mutable t0 = P256Point {}
    let mutable t1 = P256Point {}
    let mutable t2 = P256Point {}
    let mutable t3 = P256Point {}
    precomp[0] = *p
    p256_point_double_asm(&t0, p)
    p256_point_double_asm(&t1, &t0)
    p256_point_double_asm(&t2, &t1)
    p256_point_double_asm(&t3, &t2)
    precomp[1] = t0
    precomp[3] = t1
    precomp[7] = t2
    precomp[15] = t3
    p256_point_add_asm(&t0, &t0, p)
    p256_point_add_asm(&t1, &t1, p)
    p256_point_add_asm(&t2, &t2, p)
    precomp[2] = t0
    precomp[4] = t1
    precomp[8] = t2
    p256_point_double_asm(&t0, &t0)
    p256_point_double_asm(&t1, &t1)
    precomp[5] = t0
    precomp[9] = t1
    p256_point_add_asm(&t2, &t0, p)
    p256_point_add_asm(&t1, &t1, p)
    precomp[6] = t2
    precomp[10] = t1
    p256_point_double_asm(&t0, &t0)
    p256_point_double_asm(&t2, &t2)
    precomp[11] = t0
    precomp[13] = t2
    p256_point_add_asm(&t0, &t0, p)
    p256_point_add_asm(&t2, &t2, p)
    precomp[12] = t0
    precomp[14] = t2
    let mutable index = 254 as uint
    let mutable sel: integer = 0
    let mutable sign: integer = 0
    let mutable wvalue = (scalar[index / 64] >> (index % 64)) & 0x3f
    (sel, _) = booth_w5(wvalue as uint)
    p256_select(p, &precomp, sel)
    let mutable zero = sel
    while index > 4 {
        index -= 5
        p256_point_double_asm(p, p)
        p256_point_double_asm(p, p)
        p256_point_double_asm(p, p)
        p256_point_double_asm(p, p)
        p256_point_double_asm(p, p)
        if index < 192 {
            wvalue = ((scalar[index / 64] >> (index % 64)) + (scalar[index / 64 + 1] << (64 - index % 64))) & 0x3f
        } else {
            wvalue = (scalar[index / 64] >> (index % 64)) & 0x3f
        }
        (sel, sign) = booth_w5(wvalue as uint)
        p256_select(&t0, &precomp, sel)
        p256_neg_cond(&t0.y, sign)
        p256_point_add_asm(&t1, p, &t0)
        p256_mov_cond(&t1, &t1, p, sel)
        p256_mov_cond(p, &t1, &t0, zero)
        zero |= sel
    }
    p256_point_double_asm(p, p)
    p256_point_double_asm(p, p)
    p256_point_double_asm(p, p)
    p256_point_double_asm(p, p)
    p256_point_double_asm(p, p)
    wvalue = (scalar[0] << 1) & 0x3f
    (sel, sign) = booth_w5(wvalue as uint)
    p256_select(&t0, &precomp, sel)
    p256_neg_cond(&t0.y, sign)
    p256_point_add_asm(&t1, p, &t0)
    p256_mov_cond(&t1, &t1, p, sel)
    p256_mov_cond(p, &t1, &t0, zero)
}
