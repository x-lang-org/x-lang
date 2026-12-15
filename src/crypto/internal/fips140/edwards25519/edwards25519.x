// Copyright (c) 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/fips140/edwards25519/edwards25519.x
module edwards25519

import crypto.internal.fips140.check as _
import crypto.internal.fips140.edwards25519.field
import errors

struct ProjP1xP1 {
    export x: field::Element,
    export y: field::Element,
    export z: field::Element,
    export t: field::Element,
}

struct ProjP2 {
    export x: field::Element,
    export y: field::Element,
    export z: field::Element,
}

// Point represents a point on the edwards25519 curve.
// This type works similarly to math/big.Int, and all arguments and receivers
// are allowed to alias.
// The zero value is NOT valid, and it may be used only as a receiver.
export struct Point {
    _: Incomparable,
    x: field::Element,
    y: field::Element,
    z: field::Element,
    t: field::Element,
}

type Incomparable = [() -> unit; 0]

function check_initialized(points: [&Point]...) {
    for p in points {
        if p.x == (field::Element {}) and p.y == (field::Element {}) {
            panic("edwards25519: use of uninitialized Point")
        }
    }
}

struct ProjCached {
    export yplus_x: field::Element,
    export yminus_x: field::Element,
    export z: field::Element,
    export t2d: field::Element,
}

struct AffineCached {
    export yplus_x: field::Element,
    export yminus_x: field::Element,
    export t2d: field::Element,
}

export function (mutable v: &ProjP2).zero() -> &ProjP2 {
    v.x.zero()
    v.y.one()
    v.z.one()
    return v
}

// identity is the point at infinity.
let (identity, _) = (&Point {}).set_bytes([1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])

// new_identity_point returns a new Point set to the identity.
export function new_identity_point() -> &Point {
    return (&Point {}).set(identity)
}

// generator is the canonical curve basepoint. See TestGenerator for the
// correspondence of this encoding with the values in RFC 8032.
let (generator, _) = (&Point {}).set_bytes([
    0x58, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66,
    0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x66,
    0x66, 0x66
])

// new_generator_point returns a new Point set to the canonical generator.
export function new_generator_point() -> &Point {
    return (&Point {}).set(generator)
}

export function (mutable v: &ProjCached).zero() -> &ProjCached {
    v.yplus_x.one()
    v.yminus_x.one()
    v.z.one()
    v.t2d.zero()
    return v
}

export function (mutable v: &AffineCached).zero() -> &AffineCached {
    v.yplus_x.one()
    v.yminus_x.one()
    v.t2d.zero()
    return v
}

// Point.set sets v = u, and returns v.
export function (mutable v: &Point).set(u: &Point) -> &Point {
    *v = *u
    return v
}

// Point.bytes returns the canonical 32-byte encoding of v, according to RFC 8032,
// Section 5.1.2.
export function (mutable v: &Point).bytes() -> [byte] {
    let mutable buf: [byte; 32] = ([byte; 32])::zero()
    return v.bytes_inner(&buf)
}

function (mutable v: &Point).bytes_inner(buf: &[byte; 32]) -> [byte] {
    check_initialized(v)
    let mutable z_inv = field::Element {}
    let mutable x = field::Element {}
    let mutable y = field::Element {}
    z_inv.invert(&v.z)
    x.multiply(&v.x, &z_inv)
    y.multiply(&v.y, &z_inv)
    let mutable out = copy_field_element(buf, &y)
    out[31] |= (x.is_negative() << 7) as byte
    return out
}

let fe_one = (&field::Element {}).one()

// Point.set_bytes sets v = x, where x is a 32-byte encoding of v. If x does not
// represent a valid point on the curve, SetBytes returns nil and an error and
// the receiver is unchanged. Otherwise, SetBytes returns v.
// Note that SetBytes accepts all non-canonical encodings of valid points.
// That is, it follows decoding rules that match most implementations in
// the ecosystem rather than RFC 8032.
export function (mutable v: &Point).set_bytes(x: [byte]) -> (&Point, Error) {
    let (y, err) = (&field::Element {}).set_bytes(x)
    if err != nil {
        return (nil, errors::new("edwards25519: invalid point encoding length"))
    }
    let y2 = (&field::Element {}).square(y)
    let u = (&field::Element {}).subtract(y2, fe_one)
    let mutable vv = (&field::Element {}).multiply(y2, d)
    vv = vv.add(vv, fe_one)
    let (mutable xx, was_square) = (&field::Element {}).sqrt_ratio(u, vv)
    if was_square == 0 {
        return (nil, errors::new("edwards25519: invalid point encoding"))
    }
    let xx_neg = (&field::Element {}).negate(xx)
    xx = xx.select(xx_neg, xx, (x[31] >> 7) as integer)
    v.x.set(xx)
    v.y.set(y)
    v.z.one()
    v.t.multiply(xx, y)
    return (v, nil)
}

function copy_field_element(buf: &[byte; 32], mutable v: &field::Element) -> [byte] {
    buf[..].copy_from(v.bytes())
    return buf[..]
}

export function (mutable v: &ProjP2).from_p1x_p1(mutable p: &ProjP1xP1) -> &ProjP2 {
    v.x.multiply(&p.x, &p.t)
    v.y.multiply(&p.y, &p.z)
    v.z.multiply(&p.z, &p.t)
    return v
}

export function (mutable v: &ProjP2).from_p3(mutable p: &Point) -> &ProjP2 {
    v.x.set(&p.x)
    v.y.set(&p.y)
    v.z.set(&p.z)
    return v
}

function (mutable v: &Point).from_p1x_p1(mutable p: &ProjP1xP1) -> &Point {
    v.x.multiply(&p.x, &p.t)
    v.y.multiply(&p.y, &p.z)
    v.z.multiply(&p.z, &p.t)
    v.t.multiply(&p.x, &p.y)
    return v
}

function (mutable v: &Point).from_p2(mutable p: &ProjP2) -> &Point {
    v.x.multiply(&p.x, &p.z)
    v.y.multiply(&p.y, &p.z)
    v.z.square(&p.z)
    v.t.multiply(&p.x, &p.y)
    return v
}

// d is a constant in the curve equation.
let (d, _) = (&field::Element {}).set_bytes([
    0xa3, 0x78, 0x59, 0x13, 0xca, 0x4d, 0xeb, 0x75, 0xab, 0xd8, 0x41, 0x41, 0x4d, 0x0a, 0x70,
    0x00, 0x98, 0xe8, 0x79, 0x77, 0x79, 0x40, 0xc7, 0x8c, 0x73, 0xfe, 0x6f, 0x2b, 0xee, 0x6c,
    0x03, 0x52
])

let d2 = (&field::Element {}).add(d, d)

export function (mutable v: &ProjCached).from_p3(mutable p: &Point) -> &ProjCached {
    v.yplus_x.add(&p.y, &p.x)
    v.yminus_x.subtract(&p.y, &p.x)
    v.z.set(&p.z)
    v.t2d.multiply(&p.t, d2)
    return v
}

export function (mutable v: &AffineCached).from_p3(mutable p: &Point) -> &AffineCached {
    v.yplus_x.add(&p.y, &p.x)
    v.yminus_x.subtract(&p.y, &p.x)
    v.t2d.multiply(&p.t, d2)
    let mutable inv_z = field::Element {}
    inv_z.invert(&p.z)
    v.yplus_x.multiply(&v.yplus_x, &inv_z)
    v.yminus_x.multiply(&v.yminus_x, &inv_z)
    v.t2d.multiply(&v.t2d, &inv_z)
    return v
}

// Point.add sets v = p + q, and returns v.
export function (mutable v: &Point).add(p: &Point, q: &Point) -> &Point {
    check_initialized(p, q)
    let q_cached = (&ProjCached {}).from_p3(q)
    let result = (&ProjP1xP1 {}).add(p, q_cached)
    return v.from_p1x_p1(result)
}

// Point.subtract sets v = p - q, and returns v.
export function (mutable v: &Point).subtract(p: &Point, q: &Point) -> &Point {
    check_initialized(p, q)
    let q_cached = (&ProjCached {}).from_p3(q)
    let result = (&ProjP1xP1 {}).sub(p, q_cached)
    return v.from_p1x_p1(result)
}

export function (mutable v: &ProjP1xP1).add(mutable p: &Point, mutable q: &ProjCached) -> &ProjP1xP1 {
    let mutable yplus_x = field::Element {}
    let mutable yminus_x = field::Element {}
    let mutable pp = field::Element {}
    let mutable mm = field::Element {}
    let mutable tt2d = field::Element {}
    let mutable zz2 = field::Element {}
    yplus_x.add(&p.y, &p.x)
    yminus_x.subtract(&p.y, &p.x)
    pp.multiply(&yplus_x, &q.yplus_x)
    mm.multiply(&yminus_x, &q.yminus_x)
    tt2d.multiply(&p.t, &q.t2d)
    zz2.multiply(&p.z, &q.z)
    zz2.add(&zz2, &zz2)
    v.x.subtract(&pp, &mm)
    v.y.add(&pp, &mm)
    v.z.add(&zz2, &tt2d)
    v.t.subtract(&zz2, &tt2d)
    return v
}

export function (mutable v: &ProjP1xP1).sub(mutable p: &Point, mutable q: &ProjCached) -> &ProjP1xP1 {
    let mutable yplus_x = field::Element {}
    let mutable yminus_x = field::Element {}
    let mutable pp = field::Element {}
    let mutable mm = field::Element {}
    let mutable tt2d = field::Element {}
    let mutable zz2 = field::Element {}
    yplus_x.add(&p.y, &p.x)
    yminus_x.subtract(&p.y, &p.x)
    pp.multiply(&yplus_x, &q.yminus_x)
    mm.multiply(&yminus_x, &q.yplus_x)
    tt2d.multiply(&p.t, &q.t2d)
    zz2.multiply(&p.z, &q.z)
    zz2.add(&zz2, &zz2)
    v.x.subtract(&pp, &mm)
    v.y.add(&pp, &mm)
    v.z.subtract(&zz2, &tt2d)
    v.t.add(&zz2, &tt2d)
    return v
}

export function (mutable v: &ProjP1xP1).add_affine(mutable p: &Point, mutable q: &AffineCached) -> &ProjP1xP1 {
    let mutable yplus_x = field::Element {}
    let mutable yminus_x = field::Element {}
    let mutable pp = field::Element {}
    let mutable mm = field::Element {}
    let mutable tt2d = field::Element {}
    let mutable z2 = field::Element {}
    yplus_x.add(&p.y, &p.x)
    yminus_x.subtract(&p.y, &p.x)
    pp.multiply(&yplus_x, &q.yplus_x)
    mm.multiply(&yminus_x, &q.yminus_x)
    tt2d.multiply(&p.t, &q.t2d)
    z2.add(&p.z, &p.z)
    v.x.subtract(&pp, &mm)
    v.y.add(&pp, &mm)
    v.z.add(&z2, &tt2d)
    v.t.subtract(&z2, &tt2d)
    return v
}

export function (mutable v: &ProjP1xP1).sub_affine(mutable p: &Point, mutable q: &AffineCached) -> &ProjP1xP1 {
    let mutable yplus_x = field::Element {}
    let mutable yminus_x = field::Element {}
    let mutable pp = field::Element {}
    let mutable mm = field::Element {}
    let mutable tt2d = field::Element {}
    let mutable z2 = field::Element {}
    yplus_x.add(&p.y, &p.x)
    yminus_x.subtract(&p.y, &p.x)
    pp.multiply(&yplus_x, &q.yminus_x)
    mm.multiply(&yminus_x, &q.yplus_x)
    tt2d.multiply(&p.t, &q.t2d)
    z2.add(&p.z, &p.z)
    v.x.subtract(&pp, &mm)
    v.y.add(&pp, &mm)
    v.z.subtract(&z2, &tt2d)
    v.t.add(&z2, &tt2d)
    return v
}

export function (mutable v: &ProjP1xP1).double(mutable p: &ProjP2) -> &ProjP1xP1 {
    let mutable xx = field::Element {}
    let mutable yy = field::Element {}
    let mutable zz2 = field::Element {}
    let mutable xplus_ysq = field::Element {}
    xx.square(&p.x)
    yy.square(&p.y)
    zz2.square(&p.z)
    zz2.add(&zz2, &zz2)
    xplus_ysq.add(&p.x, &p.y)
    xplus_ysq.square(&xplus_ysq)
    v.y.add(&yy, &xx)
    v.z.subtract(&yy, &xx)
    v.x.subtract(&xplus_ysq, &v.y)
    v.t.subtract(&zz2, &v.z)
    return v
}

// Point.negate sets v = -p, and returns v.
export function (mutable v: &Point).negate(mutable p: &Point) -> &Point {
    check_initialized(p)
    v.x.negate(&p.x)
    v.y.set(&p.y)
    v.z.set(&p.z)
    v.t.negate(&p.t)
    return v
}

// Point.equal returns 1 if v is equivalent to u, and 0 otherwise.
export function (mutable v: &Point).equal(mutable u: &Point) -> integer {
    check_initialized(v, u)
    let mutable t1 = field::Element {}
    let mutable t2 = field::Element {}
    let mutable t3 = field::Element {}
    let mutable t4 = field::Element {}
    t1.multiply(&v.x, &u.z)
    t2.multiply(&u.x, &v.z)
    t3.multiply(&v.y, &u.z)
    t4.multiply(&u.y, &v.z)
    return t1.equal(&t2) & t3.equal(&t4)
}

// ProjCached.select sets v to a if cond == 1 and to b if cond == 0.
export function (mutable v: &ProjCached).select(mutable a: &ProjCached, mutable b: &ProjCached, cond: integer) -> &ProjCached {
    v.yplus_x.select(&a.yplus_x, &b.yplus_x, cond)
    v.yminus_x.select(&a.yminus_x, &b.yminus_x, cond)
    v.z.select(&a.z, &b.z, cond)
    v.t2d.select(&a.t2d, &b.t2d, cond)
    return v
}

// AffineCached.select sets v to a if cond == 1 and to b if cond == 0.
export function (mutable v: &AffineCached).select(mutable a: &AffineCached, mutable b: &AffineCached, cond: integer) -> &AffineCached {
    v.yplus_x.select(&a.yplus_x, &b.yplus_x, cond)
    v.yminus_x.select(&a.yminus_x, &b.yminus_x, cond)
    v.t2d.select(&a.t2d, &b.t2d, cond)
    return v
}

// ProjCached.cond_neg negates v if cond == 1 and leaves it unchanged if cond == 0.
export function (mutable v: &ProjCached).cond_neg(cond: integer) -> &ProjCached {
    v.yplus_x.swap(&v.yminus_x, cond)
    v.t2d.select((&field::Element {}).negate(&v.t2d), &v.t2d, cond)
    return v
}

// AffineCached.cond_neg negates v if cond == 1 and leaves it unchanged if cond == 0.
export function (mutable v: &AffineCached).cond_neg(cond: integer) -> &AffineCached {
    v.yplus_x.swap(&v.yminus_x, cond)
    v.t2d.select((&field::Element {}).negate(&v.t2d), &v.t2d, cond)
    return v
}
