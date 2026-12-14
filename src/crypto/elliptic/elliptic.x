// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package elliptic implements the standard NIST P-224, P-256, P-384, and P-521
// elliptic curves over prime fields.
//
// Direct use of this package is deprecated, beyond the [P224], [P256], [P384],
// and [P521] values necessary to use [crypto/ecdsa]. Most other uses
// should migrate to the more efficient and safer [crypto/ecdh], or to
// third-party modules for lower-level functionality.

// Translated from go1.27.5 src/crypto/elliptic/elliptic.go
module elliptic

import io
import math.big
import sync

// A Curve represents a short-form Weierstrass curve with a=-3.
// The behavior of Add, Double, and ScalarMult when the input is not a point on
// the curve is undefined.
// Note that the conventional point at infinity (0, 0) is not considered on the
// curve, although it can be returned by Add, Double, ScalarMult, or
// ScalarBaseMult (but not the `unmarshal` or `unmarshal_compressed` functions).
// Using Curve implementations besides those returned by `p224`, `p256`, `p384`,
// and `p521` is deprecated.
export interface Curve {
    function params() -> &CurveParams
    function is_on_curve(x: &big::Int, y: &big::Int) -> boolean
    function add(x1: &big::Int, y1: &big::Int, x2: &big::Int, y2: &big::Int) -> (&big::Int, &big::Int)
    function double(x1: &big::Int, y1: &big::Int) -> (&big::Int, &big::Int)
    function scalar_mult(x1: &big::Int, y1: &big::Int, k: [byte]) -> (&big::Int, &big::Int)
    function scalar_base_mult(k: [byte]) -> (&big::Int, &big::Int)
}

let mask: [byte] = [0xff, 0x1, 0x3, 0x7, 0xf, 0x1f, 0x3f, 0x7f]

// generate_key returns a public/private key pair. The private key is
// generated using the given reader, which must return random data.
// Deprecated: for ECDH, use the GenerateKey methods of the [crypto/ecdh] package;
// for ECDSA, use the GenerateKey function of the crypto/ecdsa package.
export function generate_key(curve: Curve, rand: io::Reader) -> ([byte], &big::Int, &big::Int, Error) {
    let mutable priv: [byte] = nil
    let mutable x: &big::Int = nil
    let mutable y: &big::Int = nil
    let mutable err: Error = nil
    let mutable n = curve.params().n
    let bit_size = n.bit_len()
    let byte_len = (bit_size + 7) / 8
    priv = ([byte])::with_length(byte_len)
    while x == nil {
        (_, err) = io::read_full(rand, priv)
        if err != nil {
            return (priv, x, y, err)
        }
        priv[0] &= mask[bit_size % 8]
        priv[1] ^= 0x42
        if (&big::Int {}).set_bytes(priv).cmp(n) >= 0 {
            continue
        }
        (x, y) = curve.scalar_base_mult(priv)
    }
    return (priv, x, y, err)
}

// marshal converts a point on the curve into the uncompressed form specified in
// SEC 1, Version 2.0, Section 2.3.3. If the point is not on the curve (or is
// the conventional point at infinity), the behavior is undefined.
// Deprecated: for ECDH, use the crypto/ecdh package. This function returns an
// encoding equivalent to that of PublicKey.Bytes in crypto/ecdh.
export function marshal(curve: Curve, mutable x: &big::Int, mutable y: &big::Int) -> [byte] {
    panic_if_not_on_curve(curve, x, y)
    let byte_len = (curve.params().bit_size + 7) / 8
    let mutable ret = ([byte])::with_length(1 + 2 * byte_len)
    ret[0] = 4
    x.fill_bytes(ret[1..<1 + byte_len])
    y.fill_bytes(ret[1 + byte_len..<1 + 2 * byte_len])
    return ret
}

// marshal_compressed converts a point on the curve into the compressed form
// specified in SEC 1, Version 2.0, Section 2.3.3. If the point is not on the
// curve (or is the conventional point at infinity), the behavior is undefined.
export function marshal_compressed(curve: Curve, mutable x: &big::Int, mutable y: &big::Int) -> [byte] {
    panic_if_not_on_curve(curve, x, y)
    let byte_len = (curve.params().bit_size + 7) / 8
    let mutable compressed = ([byte])::with_length(1 + byte_len)
    compressed[0] = (y.bit(0) as byte) | 2
    x.fill_bytes(compressed[1..])
    return compressed
}

// Unmarshaler is implemented by curves with their own constant-time Unmarshal.
// There isn't an equivalent interface for Marshal/MarshalCompressed because
// that doesn't involve any mathematical operations, only FillBytes and Bit.
interface Unmarshaler {
    function unmarshal(_: [byte]) -> (&big::Int, &big::Int)
    function unmarshal_compressed(_: [byte]) -> (&big::Int, &big::Int)
}

// unmarshal converts a point, serialized by `marshal`, into an x, y pair. It is
// an error if the point is not in uncompressed form, is not on the curve, or is
// the point at infinity. On error, x = nil.
// Deprecated: for ECDH, use the crypto/ecdh package. This function accepts an
// encoding equivalent to that of the NewPublicKey methods in crypto/ecdh.
export function unmarshal(curve: Curve, data: [byte]) -> (&big::Int, &big::Int) {
    let mutable x: &big::Int = nil
    let mutable y: &big::Int = nil
    {
        let (c, ok) = try_as<Unmarshaler>(curve)
        if ok {
            return c.unmarshal(data)
        }
    }
    let byte_len = (curve.params().bit_size + 7) / 8
    if data.length() != 1 + 2 * byte_len {
        return (nil, nil)
    }
    if data[0] != 4 {
        return (nil, nil)
    }
    let p = curve.params().p
    x = (&big::Int {}).set_bytes(data[1..<1 + byte_len])
    y = (&big::Int {}).set_bytes(data[1 + byte_len..])
    if x.cmp(p) >= 0 or y.cmp(p) >= 0 {
        return (nil, nil)
    }
    if not curve.is_on_curve(x, y) {
        return (nil, nil)
    }
    return (x, y)
}

// unmarshal_compressed converts a point, serialized by `marshal_compressed`, into
// an x, y pair. It is an error if the point is not in compressed form, is not
// on the curve, or is the point at infinity. On error, x = nil.
export function unmarshal_compressed(curve: Curve, data: [byte]) -> (&big::Int, &big::Int) {
    let mutable x: &big::Int = nil
    let mutable y: &big::Int = nil
    {
        let (c, ok) = try_as<Unmarshaler>(curve)
        if ok {
            return c.unmarshal_compressed(data)
        }
    }
    let byte_len = (curve.params().bit_size + 7) / 8
    if data.length() != 1 + byte_len {
        return (nil, nil)
    }
    if data[0] != 2 and data[0] != 3 {
        return (nil, nil)
    }
    let p = curve.params().p
    x = (&big::Int {}).set_bytes(data[1..])
    if x.cmp(p) >= 0 {
        return (nil, nil)
    }
    y = curve.params().polynomial(x)
    y = y.mod_sqrt(y, p)
    if y == nil {
        return (nil, nil)
    }
    if y.bit(0) as byte != data[0] & 1 {
        y.neg(y).mod(y, p)
    }
    if not curve.is_on_curve(x, y) {
        return (nil, nil)
    }
    return (x, y)
}

function panic_if_not_on_curve(curve: Curve, mutable x: &big::Int, mutable y: &big::Int) {
    if x.sign() == 0 and y.sign() == 0 {
        return
    }
    if not curve.is_on_curve(x, y) {
        panic("crypto/elliptic: attempted operation on invalid point")
    }
}

let mutable initonce = sync::Once {}

function init_all() {
    init_p224()
    init_p256()
    init_p384()
    init_p521()
}

// p224 returns a `Curve` which implements NIST P-224 (FIPS 186-3, section D.2.2),
// also known as secp224r1. The CurveParams.Name of this `Curve` is "P-224".
// Multiple invocations of this function will return the same value, so it can
// be used for equality checks and switch statements.
// The cryptographic operations are implemented using constant-time algorithms.
export function p224() -> Curve {
    initonce.do(init_all)
    return p224_inner
}

// p256 returns a `Curve` which implements NIST P-256 (FIPS 186-3, section D.2.3),
// also known as secp256r1 or prime256v1. The CurveParams.Name of this `Curve` is
// "P-256".
// Multiple invocations of this function will return the same value, so it can
// be used for equality checks and switch statements.
// The cryptographic operations are implemented using constant-time algorithms.
export function p256() -> Curve {
    initonce.do(init_all)
    return p256_inner
}

// p384 returns a `Curve` which implements NIST P-384 (FIPS 186-3, section D.2.4),
// also known as secp384r1. The CurveParams.Name of this `Curve` is "P-384".
// Multiple invocations of this function will return the same value, so it can
// be used for equality checks and switch statements.
// The cryptographic operations are implemented using constant-time algorithms.
export function p384() -> Curve {
    initonce.do(init_all)
    return p384_inner
}

// p521 returns a `Curve` which implements NIST P-521 (FIPS 186-3, section D.2.5),
// also known as secp521r1. The CurveParams.Name of this `Curve` is "P-521".
// Multiple invocations of this function will return the same value, so it can
// be used for equality checks and switch statements.
// The cryptographic operations are implemented using constant-time algorithms.
export function p521() -> Curve {
    initonce.do(init_all)
    return p521_inner
}
