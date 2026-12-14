// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ecdh implements Elliptic Curve Diffie-Hellman over
// NIST curves and Curve25519.

// Translated from go1.27.5 src/crypto/ecdh/ecdh.go
module ecdh

import crypto
import crypto.internal.boring
import crypto.internal.fips140.ecdh
import crypto.subtle
import errors
import io

export interface Curve {
    function generate_key(rand: io::Reader) -> (&PrivateKey, Error)
    function new_private_key(key: [byte]) -> (&PrivateKey, Error)
    function new_public_key(key: [byte]) -> (&PublicKey, Error)
    private function ecdh(local: &PrivateKey, remote: &PublicKey) -> ([byte], Error)
}

// PublicKey is an ECDH public key, usually a peer's ECDH share sent over the wire.
// These keys can be parsed with [crypto/x509.ParsePKIXPublicKey] and encoded
// with [crypto/x509.MarshalPKIXPublicKey]. For NIST curves, they then need to
// be converted with [crypto/ecdsa.PublicKey.ECDH] after parsing.
export struct PublicKey {
    curve_field: Curve,
    public_key: [byte],
    boring: &boring::PublicKeyECDH,
    fips: &ecdh::PublicKey,
}

// PublicKey.bytes returns a copy of the encoding of the public key.
export function (k: &PublicKey).bytes() -> [byte] {
    let buf: [byte; 133] = ([byte; 133])::zero()
    return buf[..<0].extend(k.public_key)
}

// PublicKey.equal returns whether x represents the same public key as k.
// Note that there can be equivalent public keys with different encodings which
// would return false from this check but behave the same way as inputs to ECDH.
// This check is performed in constant time as long as the key types and their
// curve match.
export function (k: &PublicKey).equal(x: crypto::PublicKey) -> boolean {
    let (xx, ok) = try_as<&PublicKey>(x)
    if not ok {
        return false
    }
    return k.curve_field == xx.curve_field and subtle::constant_time_compare(k.public_key, xx.public_key) == 1
}

export function (k: &PublicKey).curve() -> Curve {
    return k.curve_field
}

// KeyExchanger is an interface for an opaque private key that can be used for
// key exchange operations. For example, an ECDH key kept in a hardware module.
// It is implemented by `PrivateKey`.
export interface KeyExchanger {
    function public_key() -> &PublicKey
    function curve() -> Curve
    function ecdh(_: &PublicKey) -> ([byte], Error)
}

// PrivateKey is an ECDH private key, usually kept secret.
// These keys can be parsed with [crypto/x509.ParsePKCS8PrivateKey] and encoded
// with [crypto/x509.MarshalPKCS8PrivateKey]. For NIST curves, they then need to
// be converted with [crypto/ecdsa.PrivateKey.ECDH] after parsing.
export struct PrivateKey {
    curve_field: Curve,
    private_key: [byte],
    public_key_field: &PublicKey,
    boring: &boring::PrivateKeyECDH,
    fips: &ecdh::PrivateKey,
}

// PrivateKey.ecdh performs an ECDH exchange and returns the shared secret. The `PrivateKey`
// and `PublicKey` must use the same curve.
// For NIST curves, this performs ECDH as specified in SEC 1, Version 2.0,
// Section 3.3.1, and returns the x-coordinate encoded according to SEC 1,
// Version 2.0, Section 2.3.5. The result is never the point at infinity.
// This is also known as the Shared Secret Computation of the Ephemeral Unified
// Model scheme specified in NIST SP 800-56A Rev. 3, Section 6.1.2.2.
// For `x25519`, this performs ECDH as specified in RFC 7748, Section 6.1. If
// the result is the all-zero value, ECDH returns an error.
export function (k: &PrivateKey).ecdh(remote: &PublicKey) -> ([byte], Error) {
    if k.curve_field != remote.curve_field {
        return (nil, errors::new("crypto/ecdh: private key and public key curves do not match"))
    }
    return k.curve_field.ecdh(k, remote)
}

// PrivateKey.bytes returns a copy of the encoding of the private key.
export function (k: &PrivateKey).bytes() -> [byte] {
    let buf: [byte; 66] = ([byte; 66])::zero()
    return buf[..<0].extend(k.private_key)
}

// PrivateKey.equal returns whether x represents the same private key as k.
// Note that there can be equivalent private keys with different encodings which
// would return false from this check but behave the same way as inputs to [ECDH].
// This check is performed in constant time as long as the key types and their
// curve match.
export function (k: &PrivateKey).equal(x: crypto::PrivateKey) -> boolean {
    let (xx, ok) = try_as<&PrivateKey>(x)
    if not ok {
        return false
    }
    return k.curve_field == xx.curve_field and subtle::constant_time_compare(k.private_key, xx.private_key) == 1
}

export function (k: &PrivateKey).curve() -> Curve {
    return k.curve_field
}

export function (k: &PrivateKey).public_key() -> &PublicKey {
    return k.public_key_field
}

// PrivateKey.public implements the implicit interface of all standard library private
// keys. See the docs of `crypto::PrivateKey`.
export function (mutable k: &PrivateKey).public() -> crypto::PublicKey {
    return k.public_key()
}
