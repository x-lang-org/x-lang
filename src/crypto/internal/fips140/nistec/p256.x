// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !arm64 && !ppc64le && !s390x) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/nistec/p256.go
module nistec

import crypto.internal.constanttime
import crypto.internal.fips140.nistec.fiat
import crypto.internal.fips140deps.byteorder
import crypto.internal.fips140deps.cpu
import errors
import math.bits
import sync
import unsafe

// P256Point is a P-256 point. The zero value is NOT valid.
export struct P256Point {
    x: fiat::P256Element,
    y: fiat::P256Element,
    z: fiat::P256Element,
}

//go:linkname new_p256_point crypto/internal/fips140/nistec.NewP256Point
// new_p256_point returns a new P256Point representing the point at infinity point.
export function new_p256_point() -> &P256Point {
    let mutable p = &P256Point {}
    p.y.one()
    return p
}

// P256Point.set_generator sets p to the canonical generator and returns p.
export function (mutable p: &P256Point).set_generator() -> &P256Point {
    p.x.set_bytes([
        0x6b, 0x17, 0xd1, 0xf2, 0xe1, 0x2c, 0x42, 0x47, 0xf8, 0xbc, 0xe6, 0xe5, 0x63, 0xa4, 0x40,
        0xf2, 0x77, 0x3, 0x7d, 0x81, 0x2d, 0xeb, 0x33, 0xa0, 0xf4, 0xa1, 0x39, 0x45, 0xd8, 0x98,
        0xc2, 0x96
    ])
    p.y.set_bytes([
        0x4f, 0xe3, 0x42, 0xe2, 0xfe, 0x1a, 0x7f, 0x9b, 0x8e, 0xe7, 0xeb, 0x4a, 0x7c, 0xf, 0x9e,
        0x16, 0x2b, 0xce, 0x33, 0x57, 0x6b, 0x31, 0x5e, 0xce, 0xcb, 0xb6, 0x40, 0x68, 0x37, 0xbf,
        0x51, 0xf5
    ])
    p.z.one()
    return p
}

// P256Point.set sets p = q and returns p.
export function (mutable p: &P256Point).set(mutable q: &P256Point) -> &P256Point {
    p.x.set(&q.x)
    p.y.set(&q.y)
    p.z.set(&q.z)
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
    when {
        b.length() == 1 and b[0] == 0 => {
            return (p.set(new_p256_point()), nil)
        }
        b.length() == P256_UNCOMPRESSED_LENGTH and b[0] == 4 => {
            let (x, mutable err) = (&fiat::P256Element {}).set_bytes(b[1..<1 + P256_ELEMENT_LENGTH])
            if err != nil {
                return (nil, err)
            }
            let mutable y: &fiat::P256Element = nil
            (y, err) = (&fiat::P256Element {}).set_bytes(b[1 + P256_ELEMENT_LENGTH..])
            if err != nil {
                return (nil, err)
            }
            {
                let err = p256_check_on_curve(x, y)
                if err != nil {
                    return (nil, err)
                }
            }
            p.x.set(x)
            p.y.set(y)
            p.z.one()
            return (p, nil)
        }
        b.length() == P256_COMPRESSED_LENGTH and (b[0] == 2 or b[0] == 3) => {
            let (x, err) = (&fiat::P256Element {}).set_bytes(b[1..])
            if err != nil {
                return (nil, err)
            }
            let mutable y = p256_polynomial(&fiat::P256Element {}, x)
            if not p256_sqrt(y, y) {
                return (nil, errors::new("invalid P256 compressed point encoding"))
            }
            let mutable other_root = &fiat::P256Element {}
            other_root.sub(other_root, y)
            let cond = (y.bytes()[P256_ELEMENT_LENGTH - 1] & 1) ^ (b[0] & 1)
            y.select(other_root, y, cond as integer)
            p.x.set(x)
            p.y.set(y)
            p.z.one()
            return (p, nil)
        }
        _ => {
            return (nil, errors::new("invalid P256 point encoding"))
        }
    }
}

//go:linkname p256_b crypto/internal/fips140/nistec._p256B
let mutable p256_b: &fiat::P256Element

//go:linkname p256_b_once crypto/internal/fips140/nistec._p256BOnce
let mutable p256_b_once: sync::Once

//go:linkname p256_b_inner crypto/internal/fips140/nistec.p256B
function p256_b_inner() -> &fiat::P256Element {
    p256_b_once.do(function() {
        (p256_b, _) = (&fiat::P256Element {}).set_bytes([
            0x5a, 0xc6, 0x35, 0xd8, 0xaa, 0x3a, 0x93, 0xe7, 0xb3, 0xeb, 0xbd, 0x55, 0x76, 0x98, 0x86,
            0xbc, 0x65, 0x1d, 0x6, 0xb0, 0xcc, 0x53, 0xb0, 0xf6, 0x3b, 0xce, 0x3c, 0x3e, 0x27, 0xd2,
            0x60, 0x4b
        ])
    })
    return p256_b
}

//go:linkname p256_polynomial crypto/internal/fips140/nistec.p256Polynomial
// p256_polynomial sets y2 to x³ - 3x + b, and returns y2.
function p256_polynomial(mutable y2: &fiat::P256Element, x: &fiat::P256Element) -> &fiat::P256Element {
    y2.square(x)
    y2.mul(y2, x)
    let mutable three_x = (&fiat::P256Element {}).add(x, x)
    three_x.add(three_x, x)
    y2.sub(y2, three_x)
    return y2.add(y2, p256_b_inner())
}

//go:linkname p256_check_on_curve crypto/internal/fips140/nistec.p256CheckOnCurve
function p256_check_on_curve(x: &fiat::P256Element, y: &fiat::P256Element) -> Error {
    let mutable rhs = p256_polynomial(&fiat::P256Element {}, x)
    let lhs = (&fiat::P256Element {}).square(y)
    if rhs.equal(lhs) != 1 {
        return errors::new("P256 point not on curve")
    }
    return nil
}

// P256Point.bytes returns the uncompressed or infinity encoding of p, as specified in
// SEC 1, Version 2.0, Section 2.3.3. Note that the encoding of the point at
// infinity is shorter than all other encodings.
export function (mutable p: &P256Point).bytes() -> [byte] {
    let mutable out: [byte; P256_UNCOMPRESSED_LENGTH] = ([byte; 65])::zero()
    return p.bytes_inner(&out)
}

function (mutable p: &P256Point).bytes_inner(out: &[byte; P256_UNCOMPRESSED_LENGTH]) -> [byte] {
    if p.z.is_zero() == 1 {
        return out[..<0].appending(0)
    }
    let zinv = (&fiat::P256Element {}).invert(&p.z)
    let mutable x = (&fiat::P256Element {}).mul(&p.x, zinv)
    let mutable y = (&fiat::P256Element {}).mul(&p.y, zinv)
    let mutable buf = out[..<0].appending(4)
    buf = buf.extend(x.bytes())
    buf = buf.extend(y.bytes())
    return buf
}

// P256Point.bytes_x returns the encoding of the x-coordinate of p, as specified in SEC 1,
// Version 2.0, Section 2.3.5, or an error if p is the point at infinity.
export function (mutable p: &P256Point).bytes_x() -> ([byte], Error) {
    let mutable out: [byte; P256_ELEMENT_LENGTH] = ([byte; 32])::zero()
    return p.bytes_x_inner(&out)
}

function (mutable p: &P256Point).bytes_x_inner(out: &[byte; P256_ELEMENT_LENGTH]) -> ([byte], Error) {
    if p.z.is_zero() == 1 {
        return (nil, errors::new("P256 point is the point at infinity"))
    }
    let zinv = (&fiat::P256Element {}).invert(&p.z)
    let mutable x = (&fiat::P256Element {}).mul(&p.x, zinv)
    return (out[..<0].extend(x.bytes()), nil)
}

// P256Point.bytes_compressed returns the compressed or infinity encoding of p, as
// specified in SEC 1, Version 2.0, Section 2.3.3. Note that the encoding of the
// point at infinity is shorter than all other encodings.
export function (mutable p: &P256Point).bytes_compressed() -> [byte] {
    let mutable out: [byte; P256_COMPRESSED_LENGTH] = ([byte; 33])::zero()
    return p.bytes_compressed_inner(&out)
}

function (mutable p: &P256Point).bytes_compressed_inner(out: &[byte; P256_COMPRESSED_LENGTH]) -> [byte] {
    if p.z.is_zero() == 1 {
        return out[..<0].appending(0)
    }
    let zinv = (&fiat::P256Element {}).invert(&p.z)
    let mutable x = (&fiat::P256Element {}).mul(&p.x, zinv)
    let mutable y = (&fiat::P256Element {}).mul(&p.y, zinv)
    let mutable buf = out[..<0].appending(2)
    buf[0] |= y.bytes()[P256_ELEMENT_LENGTH - 1] & 1
    buf = buf.extend(x.bytes())
    return buf
}

// P256Point.add sets q = p1 + p2, and returns q. The points may overlap.
export function (mutable q: &P256Point).add(mutable p1: &P256Point, mutable p2: &P256Point) -> &P256Point {
    let mutable t0 = (&fiat::P256Element {}).mul(&p1.x, &p2.x)
    let mutable t1 = (&fiat::P256Element {}).mul(&p1.y, &p2.y)
    let mutable t2 = (&fiat::P256Element {}).mul(&p1.z, &p2.z)
    let mutable t3 = (&fiat::P256Element {}).add(&p1.x, &p1.y)
    let mutable t4 = (&fiat::P256Element {}).add(&p2.x, &p2.y)
    t3.mul(t3, t4)
    t4.add(t0, t1)
    t3.sub(t3, t4)
    t4.add(&p1.y, &p1.z)
    let mutable x3 = (&fiat::P256Element {}).add(&p2.y, &p2.z)
    t4.mul(t4, x3)
    x3.add(t1, t2)
    t4.sub(t4, x3)
    x3.add(&p1.x, &p1.z)
    let mutable y3 = (&fiat::P256Element {}).add(&p2.x, &p2.z)
    x3.mul(x3, y3)
    y3.add(t0, t2)
    y3.sub(x3, y3)
    let mutable z3 = (&fiat::P256Element {}).mul(p256_b_inner(), t2)
    x3.sub(y3, z3)
    z3.add(x3, x3)
    x3.add(x3, z3)
    z3.sub(t1, x3)
    x3.add(t1, x3)
    y3.mul(p256_b_inner(), y3)
    t1.add(t2, t2)
    t2.add(t1, t2)
    y3.sub(y3, t2)
    y3.sub(y3, t0)
    t1.add(y3, y3)
    y3.add(t1, y3)
    t1.add(t0, t0)
    t0.add(t1, t0)
    t0.sub(t0, t2)
    t1.mul(t4, y3)
    t2.mul(t0, y3)
    y3.mul(x3, z3)
    y3.add(y3, t2)
    x3.mul(t3, x3)
    x3.sub(x3, t1)
    z3.mul(t4, z3)
    t1.mul(t3, t0)
    z3.add(z3, t1)
    q.x.set(x3)
    q.y.set(y3)
    q.z.set(z3)
    return q
}

// P256Point.double sets q = p + p, and returns q. The points may overlap.
export function (mutable q: &P256Point).double(mutable p: &P256Point) -> &P256Point {
    let mutable t0 = (&fiat::P256Element {}).square(&p.x)
    let t1 = (&fiat::P256Element {}).square(&p.y)
    let mutable t2 = (&fiat::P256Element {}).square(&p.z)
    let mutable t3 = (&fiat::P256Element {}).mul(&p.x, &p.y)
    t3.add(t3, t3)
    let mutable z3 = (&fiat::P256Element {}).mul(&p.x, &p.z)
    z3.add(z3, z3)
    let mutable y3 = (&fiat::P256Element {}).mul(p256_b_inner(), t2)
    y3.sub(y3, z3)
    let mutable x3 = (&fiat::P256Element {}).add(y3, y3)
    y3.add(x3, y3)
    x3.sub(t1, y3)
    y3.add(t1, y3)
    y3.mul(x3, y3)
    x3.mul(x3, t3)
    t3.add(t2, t2)
    t2.add(t2, t3)
    z3.mul(p256_b_inner(), z3)
    z3.sub(z3, t2)
    z3.sub(z3, t0)
    t3.add(z3, z3)
    z3.add(z3, t3)
    t3.add(t0, t0)
    t0.add(t3, t0)
    t0.sub(t0, t2)
    t0.mul(t0, z3)
    y3.add(y3, t0)
    t0.mul(&p.y, &p.z)
    t0.add(t0, t0)
    z3.mul(t0, z3)
    x3.sub(x3, z3)
    z3.mul(t0, t1)
    z3.add(z3, z3)
    z3.add(z3, z3)
    q.x.set(x3)
    q.y.set(y3)
    q.z.set(z3)
    return q
}

// P256AffinePoint is a point in affine coordinates (x, y). x and y are still
// Montgomery domain elements. The point can't be the point at infinity.
struct P256AffinePoint {
    x: fiat::P256Element,
    y: fiat::P256Element,
}

export function (p: &P256AffinePoint).projective() -> &P256Point {
    let mutable pp = &P256Point { x: p.x, y: p.y }
    pp.z.one()
    return pp
}

// P256Point.add_affine sets q = p1 + p2, if infinity == 0, and to p1 if infinity == 1.
// p2 can't be the point at infinity as it can't be represented in affine
// coordinates, instead callers can set p2 to an arbitrary point and set
// infinity to 1.
export function (mutable q: &P256Point).add_affine(mutable p1: &P256Point, mutable p2: &P256AffinePoint, infinity: integer) -> &P256Point {
    let mutable t0 = (&fiat::P256Element {}).mul(&p1.x, &p2.x)
    let mutable t1 = (&fiat::P256Element {}).mul(&p1.y, &p2.y)
    let mutable t3 = (&fiat::P256Element {}).add(&p2.x, &p2.y)
    let mutable t4 = (&fiat::P256Element {}).add(&p1.x, &p1.y)
    t3.mul(t3, t4)
    t4.add(t0, t1)
    t3.sub(t3, t4)
    t4.mul(&p2.y, &p1.z)
    t4.add(t4, &p1.y)
    let mutable y3 = (&fiat::P256Element {}).mul(&p2.x, &p1.z)
    y3.add(y3, &p1.x)
    let mutable z3 = (&fiat::P256Element {}).mul(p256_b_inner(), &p1.z)
    let mutable x3 = (&fiat::P256Element {}).sub(y3, z3)
    z3.add(x3, x3)
    x3.add(x3, z3)
    z3.sub(t1, x3)
    x3.add(t1, x3)
    y3.mul(p256_b_inner(), y3)
    t1.add(&p1.z, &p1.z)
    let mutable t2 = (&fiat::P256Element {}).add(t1, &p1.z)
    y3.sub(y3, t2)
    y3.sub(y3, t0)
    t1.add(y3, y3)
    y3.add(t1, y3)
    t1.add(t0, t0)
    t0.add(t1, t0)
    t0.sub(t0, t2)
    t1.mul(t4, y3)
    t2.mul(t0, y3)
    y3.mul(x3, z3)
    y3.add(y3, t2)
    x3.mul(t3, x3)
    x3.sub(x3, t1)
    z3.mul(t4, z3)
    t1.mul(t3, t0)
    z3.add(z3, t1)
    q.x.select(&p1.x, x3, infinity)
    q.y.select(&p1.y, y3, infinity)
    q.z.select(&p1.z, z3, infinity)
    return q
}

// P256Point.select sets q to p1 if cond == 1, and to p2 if cond == 0.
export function (mutable q: &P256Point).select(mutable p1: &P256Point, mutable p2: &P256Point, cond: integer) -> &P256Point {
    q.x.select(&p1.x, &p2.x, cond)
    q.y.select(&p1.y, &p2.y, cond)
    q.z.select(&p1.z, &p2.z, cond)
    return q
}

// P256OrdElement is a P-256 scalar field element in [0, ord(G)-1]
// as four uint64 limbs in little-endian order.
type P256OrdElement = [uint64; 4]

// P256OrdElement.set_bytes sets s to the big-endian value of x, reducing it as necessary.
export function (mutable s: &P256OrdElement).set_bytes(x: [byte]) -> (&P256OrdElement, Error) {
    if x.length() != 32 {
        return (nil, errors::new("invalid scalar length"))
    }
    s[0] = byteorder::be_uint64(x[24..])
    s[1] = byteorder::be_uint64(x[16..])
    s[2] = byteorder::be_uint64(x[8..])
    s[3] = byteorder::be_uint64(x[..])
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
    return (s, nil)
}

export function (s: &P256OrdElement).bytes() -> [byte] {
    let out: [byte; 32] = ([byte; 32])::zero()
    byteorder::be_put_uint64(out[24..], s[0])
    byteorder::be_put_uint64(out[16..], s[1])
    byteorder::be_put_uint64(out[8..], s[2])
    byteorder::be_put_uint64(out[..], s[3])
    return out[..]
}

// P256OrdElement.rsh returns the 64 least significant bits of x >> n. n must be lower
// than 256. The value of n leaks through timing side-channels.
export function (s: &P256OrdElement).rsh(mutable n: integer) -> uint64 {
    let i = n / 64
    n = n % 64
    let mutable res = s[i] >> n
    {
        let i = i + 1
        if i < s.length() {
            res |= s[i] << (64 - n)
        }
    }
    return res
}

// P256Table is a table of the first 16 multiples of a point. Points are stored
// at an index offset of -1 so [8]P is at index 7, P is at 0, and [16]P is at 15.
// [0]P is the point at infinity and it's not stored.
type P256Table = [P256Point; 16]

// P256Table.select selects the n-th multiple of the table base point into p. It works in
// constant time. n must be in [0, 16]. If n is 0, p is set to the identity point.
export function (mutable table: &P256Table).select(mutable p: &P256Point, n: uint8) {
    if n > 16 {
        panic("nistec: internal error: p256Table called with out-of-bounds value")
    }
    p.set(new_p256_point())
    {
        let mutable i = 1 as uint8
        while i <= 16 {
            let cond = constanttime::byte_eq(i, n)
            p.select(&table[i - 1], p, cond)
            i += 1
        }
    }
}

// P256Table.compute populates the table to the first 16 multiples of q.
export function (mutable table: &P256Table).compute(q: &P256Point) -> &P256Table {
    table[0].set(q)
    {
        let mutable i = 1
        while i < 16 {
            table[i].double(&table[i / 2])
            if i + 1 < 16 {
                table[i + 1].add(&table[i], q)
            }
            i += 2
        }
    }
    return table
}

//go:linkname booth_w5 crypto/internal/fips140/nistec.boothW5
function booth_w5(in: uint64) -> (uint8, integer) {
    let s = ~((in >> 5) - 1)
    let mutable d = (1 << 6) - in - 1
    d = (d & s) | (in & ~s)
    d = (d >> 1) + (d & 1)
    return (d as uint8, (s & 1) as integer)
}

// P256Point.scalar_mult sets r = scalar * q, where scalar is a 32-byte big endian value,
// and returns r. If scalar is not 32 bytes long, ScalarMult returns an error
// and the receiver is unchanged.
export function (mutable p: &P256Point).scalar_mult(q: &P256Point, scalar: [byte]) -> (&P256Point, Error) {
    let (mutable s, err) = (&P256OrdElement::zero()).set_bytes(scalar)
    if err != nil {
        return (nil, err)
    }
    let mutable index = 254
    let (mutable sel, mutable sign) = booth_w5(s.rsh(index))
    _ = sign
    let mutable table = (&P256Table::zero()).compute(q)
    table.select(p, sel)
    let mutable t = new_p256_point()
    while index >= 4 {
        index -= 5
        p.double(p)
        p.double(p)
        p.double(p)
        p.double(p)
        p.double(p)
        if index >= 0 {
            (sel, sign) = booth_w5(s.rsh(index) & 0b111111)
        } else {
            let wvalue = (s[0] << 1) & 0b111111
            (sel, sign) = booth_w5(wvalue)
        }
        table.select(t, sel)
        t.negate(sign)
        p.add(p, t)
    }
    return (p, nil)
}

// P256Point.negate sets p to -p, if cond == 1, and to p if cond == 0.
export function (mutable p: &P256Point).negate(cond: integer) -> &P256Point {
    let mutable neg_y = &fiat::P256Element {}
    neg_y.sub(neg_y, &p.y)
    p.y.select(neg_y, &p.y, cond)
    return p
}

// P256AffineTable is a table of the first 32 multiples of a point. Points are
// stored at an index offset of -1 like in p256Table, and [0]P is not stored.
type P256AffineTable = [P256AffinePoint; 32]

// P256AffineTable.select selects the n-th multiple of the table base point into p. It works in
// constant time. n can be in [0, 32], but (unlike p256Table.Select) if n is 0,
// p is set to an undefined value.
export function (mutable table: &P256AffineTable).select(mutable p: &P256AffinePoint, n: uint8) {
    if n > 32 {
        panic("nistec: internal error: p256AffineTable.Select called with out-of-bounds value")
    }
    {
        let mutable i = 1 as uint8
        while i <= 32 {
            let cond = constanttime::byte_eq(i, n)
            p.x.select(&table[i - 1].x, &p.x, cond)
            p.y.select(&table[i - 1].y, &p.y, cond)
            i += 1
        }
    }
}

//go:linkname p256_generator_tables crypto/internal/fips140/nistec.p256GeneratorTables
// p256_generator_tables is a series of precomputed multiples of G, the canonical
// generator. The first p256AffineTable contains multiples of G. The second one
// multiples of [2⁶]G, the third one of [2¹²]G, and so on, where each successive
// table is the previous table doubled six times. Six is the width of the
// sliding window used in ScalarBaseMult, and having each table already
// pre-doubled lets us avoid the doublings between windows entirely. This table
// aliases into p256PrecomputedEmbed.
let mutable p256_generator_tables: &[P256AffineTable; 43]

function init() {
    let mutable p256_generator_tables_ptr = (&p256_precomputed_embed) as unsafe::Pointer
    if cpu::BIG_ENDIAN {
        let mutable new_table: [uint64; 43 * 32 * 2 * 4] = ([uint64; 11008])::zero()
        for (i, x) in p256_generator_tables_ptr as &[[byte; 8]; 43 * 32 * 2 * 4] {
            new_table[i] = byteorder::le_uint64(x[..])
        }
        p256_generator_tables_ptr = (&new_table) as unsafe::Pointer
    }
    p256_generator_tables = p256_generator_tables_ptr as &[P256AffineTable; 43]
}

//go:linkname booth_w6 crypto/internal/fips140/nistec.boothW6
function booth_w6(in: uint64) -> (uint8, integer) {
    let s = ~((in >> 6) - 1)
    let mutable d = (1 << 7) - in - 1
    d = (d & s) | (in & ~s)
    d = (d >> 1) + (d & 1)
    return (d as uint8, (s & 1) as integer)
}

// P256Point.scalar_base_mult sets p = scalar * generator, where scalar is a 32-byte big
// endian value, and returns r. If scalar is not 32 bytes long, ScalarBaseMult
// returns an error and the receiver is unchanged.
export function (mutable p: &P256Point).scalar_base_mult(scalar: [byte]) -> (&P256Point, Error) {
    let (mutable s, err) = (&P256OrdElement::zero()).set_bytes(scalar)
    if err != nil {
        return (nil, err)
    }
    let mutable index = 251
    let (mutable sel, mutable sign) = booth_w6(s.rsh(index))
    _ = sign
    let mutable t = &P256AffinePoint {}
    let mutable table = &p256_generator_tables[(index + 1) / 6]
    table.select(t, sel)
    let sel_is_zero = constanttime::byte_eq(sel, 0)
    p.select(new_p256_point(), t.projective(), sel_is_zero)
    while index >= 5 {
        index -= 6
        if index >= 0 {
            (sel, sign) = booth_w6(s.rsh(index) & 0b1111111)
        } else {
            let wvalue = (s[0] << 1) & 0b1111111
            (sel, sign) = booth_w6(wvalue)
        }
        let mutable table = &p256_generator_tables[(index + 1) / 6]
        table.select(t, sel)
        t.negate(sign)
        let sel_is_zero = constanttime::byte_eq(sel, 0)
        p.add_affine(p, t, sel_is_zero)
    }
    return (p, nil)
}

// P256AffinePoint.negate sets p to -p, if cond == 1, and to p if cond == 0.
export function (mutable p: &P256AffinePoint).negate(cond: integer) -> &P256AffinePoint {
    let mutable neg_y = &fiat::P256Element {}
    neg_y.sub(neg_y, &p.y)
    p.y.select(neg_y, &p.y, cond)
    return p
}

//go:linkname p256_sqrt crypto/internal/fips140/nistec.p256Sqrt
// p256_sqrt sets e to a square root of x. If x is not a square, p256Sqrt returns
// false and e is unchanged. e and x can overlap.
function p256_sqrt(mutable e: &fiat::P256Element, x: &fiat::P256Element) -> boolean {
    let mutable t0 = &fiat::P256Element {}
    let mutable t1 = &fiat::P256Element {}
    p256_square(t0, x, 1)
    t0.mul(x, t0)
    p256_square(t1, t0, 2)
    t0.mul(t0, t1)
    p256_square(t1, t0, 4)
    t0.mul(t0, t1)
    p256_square(t1, t0, 8)
    t0.mul(t0, t1)
    p256_square(t1, t0, 16)
    t0.mul(t0, t1)
    p256_square(t0, t0, 32)
    t0.mul(x, t0)
    p256_square(t0, t0, 96)
    t0.mul(x, t0)
    p256_square(t0, t0, 94)
    t1.square(t0)
    if t1.equal(x) != 1 {
        return false
    }
    e.set(t0)
    return true
}

//go:linkname p256_square crypto/internal/fips140/nistec.p256Square
// p256_square sets e to the square of x, repeated n times > 1.
function p256_square(mutable e: &fiat::P256Element, x: &fiat::P256Element, n: integer) {
    e.square(x)
    {
        let mutable i = 1
        while i < n {
            e.square(e)
            i += 1
        }
    }
}
