// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/elliptic/nistec.go
module elliptic

import crypto.internal.fips140.nistec
import errors
import math.big

let mutable p224_inner = &NistCurve<&nistec::P224Point> { new_point: nistec::new_p224_point }

function init_p224() {
    p224_inner.params_field = &CurveParams {
        name: "P-224",
        bit_size: 224,
        p: big_from_decimal("26959946667150639794667015087019630673557916260026308143510066298881"),
        n: big_from_decimal("26959946667150639794667015087019625940457807714424391721682722368061"),
        b: big_from_hex("b4050a850c04b3abf54132565044b0b7d7bfd8ba270b39432355ffb4"),
        gx: big_from_hex("b70e0cbd6bb4bf7f321390b94a03c1d356c21122343280d6115c1d21"),
        gy: big_from_hex("bd376388b5f723fb4c22dfe6cd4375a05a07476444d5819985007e34"),
    }
}

let mutable p256_inner = &NistCurve<&nistec::P256Point> { new_point: nistec::new_p256_point }

function init_p256() {
    p256_inner.params_field = &CurveParams {
        name: "P-256",
        bit_size: 256,
        p: big_from_decimal("115792089210356248762697446949407573530086143415290314195533631308867097853951"),
        n: big_from_decimal("115792089210356248762697446949407573529996955224135760342422259061068512044369"),
        b: big_from_hex("5ac635d8aa3a93e7b3ebbd55769886bc651d06b0cc53b0f63bce3c3e27d2604b"),
        gx: big_from_hex("6b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296"),
        gy: big_from_hex("4fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f5"),
    }
}

let mutable p384_inner = &NistCurve<&nistec::P384Point> { new_point: nistec::new_p384_point }

function init_p384() {
    p384_inner.params_field = &CurveParams {
        name: "P-384",
        bit_size: 384,
        p: big_from_decimal("394020061963944792122790401001436138050797392704654" + "46667948293404245721771496870329047266088258938001861606973112319"),
        n: big_from_decimal("394020061963944792122790401001436138050797392704654" + "46667946905279627659399113263569398956308152294913554433653942643"),
        b: big_from_hex("b3312fa7e23ee7e4988e056be3f82d19181d9c6efe8141120314088" + "f5013875ac656398d8a2ed19d2a85c8edd3ec2aef"),
        gx: big_from_hex("aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741" + "e082542a385502f25dbf55296c3a545e3872760ab7"),
        gy: big_from_hex("3617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da31" + "13b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e5f"),
    }
}

let mutable p521_inner = &NistCurve<&nistec::P521Point> { new_point: nistec::new_p521_point }

function init_p521() {
    p521_inner.params_field = &CurveParams {
        name: "P-521",
        bit_size: 521,
        p: big_from_decimal("68647976601306097149819007990813932172694353001433" + "0540939446345918554318339765605212255964066145455497729631139148" + "0858037121987999716643812574028291115057151"),
        n: big_from_decimal("68647976601306097149819007990813932172694353001433" + "0540939446345918554318339765539424505774633321719753296399637136" + "3321113864768612440380340372808892707005449"),
        b: big_from_hex("0051953eb9618e1c9a1f929a21a0b68540eea2da725b99b315f3b8" + "b489918ef109e156193951ec7e937b1652c0bd3bb1bf073573df883d2c34f1ef" + "451fd46b503f00"),
        gx: big_from_hex("00c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f8" + "28af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf9" + "7e7e31c2e5bd66"),
        gy: big_from_hex("011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817" + "afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088" + "be94769fd16650"),
    }
}

// NistCurve is a Curve implementation based on a nistec Point.
// It's a wrapper that exposes the big.Int-based Curve interface and encodes the
// legacy idiosyncrasies it requires, such as invalid and infinity point
// handling.
// To interact with the nistec package, points are encoded into and decoded from
// properly formatted byte slices. All big.Int use is limited to this package.
// Encoding and decoding is 1/1000th of the runtime of a scalar multiplication,
// so the overhead is acceptable.
struct NistCurve<Point: NistPoint<Point>> {
    new_point: () -> Point,
    params_field: &CurveParams,
}

// NistPoint is a generic constraint for the nistec Point types.
interface NistPoint<T> {
    function bytes() -> [byte]
    function set_bytes(_: [byte]) -> (T, Error)
    function add(_: T, _: T) -> T
    function double(_: T) -> T
    function scalar_mult(_: T, _: [byte]) -> (T, Error)
    function scalar_base_mult(_: [byte]) -> (T, Error)
}

export function (curve: &NistCurve<Point>).params() -> &CurveParams {
    return curve.params_field
}

export function (mutable curve: &NistCurve<Point>).is_on_curve(mutable x: &big::Int, mutable y: &big::Int) -> boolean {
    if x.sign() == 0 and y.sign() == 0 {
        return false
    }
    let (_, err) = curve.point_from_affine(x, y)
    return err == nil
}

function (curve: &NistCurve<Point>).point_from_affine(mutable x: &big::Int, mutable y: &big::Int) -> (Point, Error) {
    let p: Point = Point::zero()
    if x.sign() == 0 and y.sign() == 0 {
        return (curve.new_point(), nil)
    }
    if x.sign() < 0 or y.sign() < 0 {
        return (p, errors::new("negative coordinate"))
    }
    if x.bit_len() > curve.params_field.bit_size or y.bit_len() > curve.params_field.bit_size {
        return (p, errors::new("overflowing coordinate"))
    }
    let byte_len = (curve.params_field.bit_size + 7) / 8
    let mutable buf = ([byte])::with_length(1 + 2 * byte_len)
    buf[0] = 4
    x.fill_bytes(buf[1..<1 + byte_len])
    y.fill_bytes(buf[1 + byte_len..<1 + 2 * byte_len])
    return curve.new_point().set_bytes(buf)
}

function (curve: &NistCurve<Point>).point_to_affine(p: Point) -> (&big::Int, &big::Int) {
    let mutable x: &big::Int = nil
    let mutable y: &big::Int = nil
    let out = p.bytes()
    if out.length() == 1 and out[0] == 0 {
        return (&big::Int {}, &big::Int {})
    }
    let byte_len = (curve.params_field.bit_size + 7) / 8
    x = (&big::Int {}).set_bytes(out[1..<1 + byte_len])
    y = (&big::Int {}).set_bytes(out[1 + byte_len..])
    return (x, y)
}

export function (mutable curve: &NistCurve<Point>).add(x1: &big::Int, y1: &big::Int, x2: &big::Int, y2: &big::Int) -> (&big::Int, &big::Int) {
    let (p1, mutable err) = curve.point_from_affine(x1, y1)
    if err != nil {
        panic("crypto/elliptic: Add was called on an invalid point")
    }
    let mutable p2: Point = Point::zero()
    (p2, err) = curve.point_from_affine(x2, y2)
    if err != nil {
        panic("crypto/elliptic: Add was called on an invalid point")
    }
    return curve.point_to_affine(p1.add(p1, p2))
}

export function (mutable curve: &NistCurve<Point>).double(x1: &big::Int, y1: &big::Int) -> (&big::Int, &big::Int) {
    let (p, err) = curve.point_from_affine(x1, y1)
    if err != nil {
        panic("crypto/elliptic: Double was called on an invalid point")
    }
    return curve.point_to_affine(p.double(p))
}

// NistCurve.normalize_scalar brings the scalar within the byte size of the order of the
// curve, as expected by the nistec scalar multiplication functions.
function (mutable curve: &NistCurve<Point>).normalize_scalar(scalar: [byte]) -> [byte] {
    let byte_size = (curve.params_field.n.bit_len() + 7) / 8
    if scalar.length() == byte_size {
        return scalar
    }
    let mutable s = (&big::Int {}).set_bytes(scalar)
    if scalar.length() > byte_size {
        s.mod(s, curve.params_field.n)
    }
    let out = ([byte])::with_length(byte_size)
    return s.fill_bytes(out)
}

export function (mutable curve: &NistCurve<Point>).scalar_mult(bx: &big::Int, by: &big::Int, mutable scalar: [byte]) -> (&big::Int, &big::Int) {
    let (mutable p, mutable err) = curve.point_from_affine(bx, by)
    if err != nil {
        panic("crypto/elliptic: ScalarMult was called on an invalid point")
    }
    scalar = curve.normalize_scalar(scalar)
    (p, err) = p.scalar_mult(p, scalar)
    if err != nil {
        panic("crypto/elliptic: nistec rejected normalized scalar")
    }
    return curve.point_to_affine(p)
}

export function (mutable curve: &NistCurve<Point>).scalar_base_mult(mutable scalar: [byte]) -> (&big::Int, &big::Int) {
    scalar = curve.normalize_scalar(scalar)
    let (p, err) = curve.new_point().scalar_base_mult(scalar)
    if err != nil {
        panic("crypto/elliptic: nistec rejected normalized scalar")
    }
    return curve.point_to_affine(p)
}

export function (curve: &NistCurve<Point>).unmarshal(data: [byte]) -> (&big::Int, &big::Int) {
    let mutable x: &big::Int = nil
    let mutable y: &big::Int = nil
    if data.length() == 0 or data[0] != 4 {
        return (nil, nil)
    }
    let (_, err) = curve.new_point().set_bytes(data)
    if err != nil {
        return (nil, nil)
    }
    let byte_len = (curve.params_field.bit_size + 7) / 8
    x = (&big::Int {}).set_bytes(data[1..<1 + byte_len])
    y = (&big::Int {}).set_bytes(data[1 + byte_len..])
    return (x, y)
}

export function (mutable curve: &NistCurve<Point>).unmarshal_compressed(data: [byte]) -> (&big::Int, &big::Int) {
    if data.length() == 0 or (data[0] != 2 and data[0] != 3) {
        return (nil, nil)
    }
    let (p, err) = curve.new_point().set_bytes(data)
    if err != nil {
        return (nil, nil)
    }
    return curve.point_to_affine(p)
}

function big_from_decimal(s: string) -> &big::Int {
    let (b, ok) = (&big::Int {}).set_string(s, 10)
    if not ok {
        panic("crypto/elliptic: internal error: invalid encoding")
    }
    return b
}

function big_from_hex(s: string) -> &big::Int {
    let (b, ok) = (&big::Int {}).set_string(s, 16)
    if not ok {
        panic("crypto/elliptic: internal error: invalid encoding")
    }
    return b
}
