// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdh/x25519.go
module ecdh

import bytes
import crypto.internal.fips140.edwards25519.field
import crypto.internal.fips140only
import crypto.internal.rand
import errors
import io

let x25519_public_key_size = 32

let x25519_private_key_size = 32

let x25519_shared_secret_size = 32

// x25519 returns a `Curve` which implements the X25519 function over Curve25519
// (RFC 7748, Section 5).
// Multiple invocations of this function will return the same value, so it can
// be used for equality checks and switch statements.
export function x25519() -> Curve {
    return x25519_inner
}

let x25519_inner = &X25519Curve {}

struct X25519Curve {}

export function (c: &X25519Curve).string() -> string {
    return "X25519"
}

export function (mutable c: &X25519Curve).generate_key(mutable r: io::Reader) -> (&PrivateKey, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/ecdh: use of X25519 is not allowed in FIPS 140-only mode"))
    }
    r = rand::custom_reader(r)
    let key = ([byte])::with_length(x25519_private_key_size)
    {
        let (_, err) = io::read_full(r, key)
        if err != nil {
            return (nil, err)
        }
    }
    return c.new_private_key(key)
}

export function (c: &X25519Curve).new_private_key(key: [byte]) -> (&PrivateKey, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/ecdh: use of X25519 is not allowed in FIPS 140-only mode"))
    }
    if key.length() != x25519_private_key_size {
        return (nil, errors::new("crypto/ecdh: invalid private key size"))
    }
    let public_key = ([byte])::with_length(x25519_public_key_size)
    let x25519_basepoint = ([byte; 32]) { 9 }
    x25519_scalar_mult(public_key, key, x25519_basepoint[..])
    return (&PrivateKey { curve_field: c, private_key: bytes::clone(key), public_key_field: &PublicKey { curve_field: c, public_key: public_key } }, nil)
}

export function (c: &X25519Curve).new_public_key(key: [byte]) -> (&PublicKey, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/ecdh: use of X25519 is not allowed in FIPS 140-only mode"))
    }
    if key.length() != x25519_public_key_size {
        return (nil, errors::new("crypto/ecdh: invalid public key"))
    }
    return (&PublicKey { curve_field: c, public_key: bytes::clone(key) }, nil)
}

function (c: &X25519Curve).ecdh(local: &PrivateKey, remote: &PublicKey) -> ([byte], Error) {
    let out = ([byte])::with_length(x25519_shared_secret_size)
    x25519_scalar_mult(out, local.private_key, remote.public_key)
    if is_zero(out) {
        return (nil, errors::new("crypto/ecdh: bad X25519 remote ECDH input: low order point"))
    }
    return (out, nil)
}

function x25519_scalar_mult(dst: [byte], scalar: [byte], point: [byte]) {
    let mutable e: [byte; 32] = ([byte; 32])::zero()
    e[..].copy_from(scalar[..])
    e[0] &= 248
    e[31] &= 127
    e[31] |= 64
    let mutable x1 = field::Element {}
    let mutable x2 = field::Element {}
    let mutable z2 = field::Element {}
    let mutable x3 = field::Element {}
    let mutable z3 = field::Element {}
    let mutable tmp0 = field::Element {}
    let mutable tmp1 = field::Element {}
    x1.set_bytes(point[..])
    x2.one()
    x3.set(&x1)
    z3.one()
    let mutable swap = 0
    {
        let mutable pos = 254
        while pos >= 0 {
            let mutable b = e[pos / 8] >> ((pos & 7) as uint)
            b &= 1
            swap ^= b as integer
            x2.swap(&x3, swap)
            z2.swap(&z3, swap)
            swap = b as integer
            tmp0.subtract(&x3, &z3)
            tmp1.subtract(&x2, &z2)
            x2.add(&x2, &z2)
            z2.add(&x3, &z3)
            z3.multiply(&tmp0, &x2)
            z2.multiply(&z2, &tmp1)
            tmp0.square(&tmp1)
            tmp1.square(&x2)
            x3.add(&z3, &z2)
            z2.subtract(&z3, &z2)
            x2.multiply(&tmp1, &tmp0)
            tmp1.subtract(&tmp1, &tmp0)
            z2.square(&z2)
            z3.mult32(&tmp1, 121666)
            x3.square(&x3)
            tmp0.add(&tmp0, &z3)
            z3.multiply(&x1, &z2)
            z2.multiply(&tmp1, &tmp0)
            pos -= 1
        }
    }
    x2.swap(&x3, swap)
    z2.swap(&z3, swap)
    z2.invert(&z2)
    x2.multiply(&x2, &z2)
    dst[..].copy_from(x2.bytes())
}

// is_zero reports whether x is all zeroes in constant time.
function is_zero(x: [byte]) -> boolean {
    let mutable acc: byte = 0
    for b in x {
        acc |= b
    }
    return acc == 0
}
