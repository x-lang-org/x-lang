// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/ecdh/ecdh.go
module ecdh

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.drbg
import crypto.internal.fips140.nistec
import crypto.internal.fips140deps.byteorder
import errors
import io
import math.bits

export struct PrivateKey {
    pub: PublicKey,
    d: [byte],
}

export function (priv: &PrivateKey).bytes() -> [byte] {
    return priv.d
}

export function (mutable priv: &PrivateKey).public_key() -> &PublicKey {
    return &priv.pub
}

export struct PublicKey {
    curve: CurveID,
    q: [byte],
}

export function (pub: &PublicKey).bytes() -> [byte] {
    return pub.q
}

type CurveID = string

const P224: CurveID = "P-224"

const P256: CurveID = "P-256"

const P384: CurveID = "P-384"

const P521: CurveID = "P-521"

export struct Curve<P: Point<P>> {
    curve: CurveID,
    new_point: () -> P,
    export n: [byte],
}

// Point is a generic constraint for the [nistec] Point types.
export interface Point<P> {
    // satisfies: &nistec::P224Point | &nistec::P256Point | &nistec::P384Point | &nistec::P521Point
    function bytes() -> [byte]
    function bytes_x() -> ([byte], Error)
    function set_bytes(_: [byte]) -> (P, Error)
    function scalar_mult(_: P, _: [byte]) -> (P, Error)
    function scalar_base_mult(_: [byte]) -> (P, Error)
}

export function p224() -> &Curve<&nistec::P224Point> {
    return &Curve<&nistec::P224Point> { curve: P224, new_point: nistec::new_p224_point, n: p224_order }
}

let p224_order: [byte] = [
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0x16,
    0xa2, 0xe0, 0xb8, 0xf0, 0x3e, 0x13, 0xdd, 0x29, 0x45, 0x5c, 0x5c, 0x2a, 0x3d
]

export function p256() -> &Curve<&nistec::P256Point> {
    return &Curve<&nistec::P256Point> { curve: P256, new_point: nistec::new_p256_point, n: p256_order }
}

let p256_order: [byte] = [
    0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xbc, 0xe6, 0xfa, 0xad, 0xa7, 0x17, 0x9e, 0x84, 0xf3, 0xb9, 0xca, 0xc2, 0xfc, 0x63,
    0x25, 0x51
]

export function p384() -> &Curve<&nistec::P384Point> {
    return &Curve<&nistec::P384Point> { curve: P384, new_point: nistec::new_p384_point, n: p384_order }
}

let p384_order: [byte] = [
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xc7, 0x63, 0x4d, 0x81, 0xf4, 0x37,
    0x2d, 0xdf, 0x58, 0x1a, 0x0d, 0xb2, 0x48, 0xb0, 0xa7, 0x7a, 0xec, 0xec, 0x19, 0x6a, 0xcc,
    0xc5, 0x29, 0x73
]

export function p521() -> &Curve<&nistec::P521Point> {
    return &Curve<&nistec::P521Point> { curve: P521, new_point: nistec::new_p521_point, n: p521_order }
}

let p521_order: [byte] = [
    0x01, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff,
    0xff, 0xff, 0xff, 0xfa, 0x51, 0x86, 0x87, 0x83, 0xbf, 0x2f, 0x96, 0x6b, 0x7f, 0xcc, 0x01,
    0x48, 0xf7, 0x09, 0xa5, 0xd0, 0x3b, 0xb5, 0xc9, 0xb8, 0x89, 0x9c, 0x47, 0xae, 0xbb, 0x6f,
    0xb7, 0x1e, 0x91, 0x38, 0x64, 0x09
]

// generate_key generates a new ECDSA private key pair for the specified curve.
export function generate_key<P: Point<P>>(c: &Curve<P>, rand: io::Reader) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    loop {
        let mutable key = ([byte])::with_length(c.n.length())
        {
            let err = drbg::read_with_reader(rand, key)
            if err != nil {
                return (nil, err)
            }
        }
        key[1] ^= 0x42
        if c.curve == P521 and c.n[0] & 0b1111_1110 == 0 {
            key[0] &= 0b0000_0001
        }
        let (private_key, err) = new_private_key(c, key)
        if err != nil {
            continue
        }
        fips140::pct("ECDH PCT", function() -> Error {
            let (p1, err) = c.new_point().scalar_base_mult(private_key.d)
            if err != nil {
                return err
            }
            if not bytes::equal(p1.bytes(), private_key.pub.q) {
                return errors::new("crypto/ecdh: public key does not match private key")
            }
            return nil
        })
        return (private_key, nil)
    }
}

export function new_private_key<P: Point<P>>(c: &Curve<P>, key: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    if key.length() != c.n.length() or is_zero(key) or not is_less(key, c.n) {
        return (nil, errors::new("crypto/ecdh: invalid private key"))
    }
    let (p, err) = c.new_point().scalar_base_mult(key)
    if err != nil {
        panic("crypto/ecdh: internal error: nistec ScalarBaseMult failed for a fixed-size input")
    }
    let public_key = p.bytes()
    if public_key.length() == 1 {
        panic("crypto/ecdh: internal error: public key is the identity element")
    }
    let k = &PrivateKey { d: bytes::clone(key), pub: PublicKey { curve: c.curve, q: public_key } }
    return (k, nil)
}

export function new_public_key<P: Point<P>>(c: &Curve<P>, key: [byte]) -> (&PublicKey, Error) {
    if key.length() == 0 or key[0] != 4 {
        return (nil, errors::new("crypto/ecdh: invalid public key"))
    }
    {
        let (_, err) = c.new_point().set_bytes(key)
        if err != nil {
            return (nil, err)
        }
    }
    return (&PublicKey { curve: c.curve, q: bytes::clone(key) }, nil)
}

export function ecdh<P: Point<P>>(c: &Curve<P>, k: &PrivateKey, peer: &PublicKey) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    return ecdh_inner(c, k, peer)
}

function ecdh_inner<P: Point<P>>(c: &Curve<P>, k: &PrivateKey, peer: &PublicKey) -> ([byte], Error) {
    if c.curve != k.pub.curve {
        return (nil, errors::new("crypto/ecdh: mismatched curves"))
    }
    if k.pub.curve != peer.curve {
        return (nil, errors::new("crypto/ecdh: mismatched curves"))
    }
    if k.pub.q.length() == 1 {
        return (nil, errors::new("crypto/ecdh: public key is the identity element"))
    }
    let (p, err) = c.new_point().set_bytes(peer.q)
    if err != nil {
        return (nil, err)
    }
    {
        let (_, err) = p.scalar_mult(p, k.d)
        if err != nil {
            return (nil, err)
        }
    }
    return p.bytes_x()
}

// is_zero reports whether x is all zeroes in constant time.
function is_zero(x: [byte]) -> boolean {
    let mutable acc: byte = 0
    for b in x {
        acc |= b
    }
    return acc == 0
}

// is_less reports whether a < b, where a and b are big-endian buffers of the
// same length and shorter than 72 bytes.
function is_less(a: [byte], b: [byte]) -> boolean {
    if a.length() != b.length() {
        panic("crypto/ecdh: internal error: mismatched isLess inputs")
    }
    if a.length() > 72 {
        panic("crypto/ecdh: internal error: isLess input too large")
    }
    let mutable buf_a = ([byte])::with_length(72)
    let mutable buf_b = ([byte])::with_length(72)
    for i in 0..<a.length() {
        (buf_a[i], buf_b[i]) = (a[a.length() - i - 1], b[b.length() - i - 1])
    }
    let mutable borrow: uint64 = 0
    {
        let mutable i = 0
        while i < buf_a.length() {
            let limb_a = byteorder::le_uint64(buf_a[i..])
            let limb_b = byteorder::le_uint64(buf_b[i..])
            (_, borrow) = bits::sub64(limb_a, limb_b, borrow)
            i += 8
        }
    }
    return borrow == 1
}
