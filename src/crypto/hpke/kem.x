// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hpke/kem.go
module hpke

import crypto.ecdh
import crypto.internal.rand
import errors
import internal.byteorder
import slices

// A KEM is a Key Encapsulation Mechanism, one of the three components of an
// HPKE ciphersuite.
export interface KEM {
    function id() -> uint16
    function generate_key() -> (PrivateKey, Error)
    function new_public_key(_: [byte]) -> (PublicKey, Error)
    function new_private_key(_: [byte]) -> (PrivateKey, Error)
    function derive_key_pair(ikm: [byte]) -> (PrivateKey, Error)
    private function enc_size() -> integer
}

// new_kem returns the KEM implementation for the given KEM ID.
// Applications are encouraged to use specific implementations like `dhkem` or
// `mlkem768_x25519` instead, unless runtime agility is required.
export function new_kem(id: uint16) -> (KEM, Error) {
    when id is {
        0x0010 => {
            return (dhkem(ecdh::p256()), nil)
        }
        0x0011 => {
            return (dhkem(ecdh::p384()), nil)
        }
        0x0012 => {
            return (dhkem(ecdh::p521()), nil)
        }
        0x0020 => {
            return (dhkem(ecdh::x25519()), nil)
        }
        0x0041 => {
            return (mlkem768(), nil)
        }
        0x0042 => {
            return (mlkem1024(), nil)
        }
        0x647a => {
            return (mlkem768_x25519(), nil)
        }
        0x0050 => {
            return (mlkem768_p256(), nil)
        }
        0x0051 => {
            return (mlkem1024_p384(), nil)
        }
        _ => {
            return (nil, errors::new("unsupported KEM"))
        }
    }
}

// A PublicKey is an instantiation of a KEM (one of the three components of an
// HPKE ciphersuite) with an encapsulation key (i.e. the public key).
// A PublicKey is usually obtained from a method of the corresponding `KEM` or
// `PrivateKey`, such as `KEM.new_public_key` or `PrivateKey.public_key`.
export interface PublicKey {
    function kem() -> KEM
    function bytes() -> [byte]
    private function encap() -> ([byte], [byte], Error)
}

// A PrivateKey is an instantiation of a KEM (one of the three components of
// an HPKE ciphersuite) with a decapsulation key (i.e. the secret key).
// A PrivateKey is usually obtained from a method of the corresponding `KEM`,
// such as `KEM.generate_key` or `KEM.new_private_key`.
export interface PrivateKey {
    function kem() -> KEM
    function bytes() -> ([byte], Error)
    function public_key() -> PublicKey
    private function decap(enc: [byte]) -> ([byte], Error)
}

struct DhKEM {
    kdf: KDF,
    id_field: uint16,
    curve: ecdh::Curve,
    export nsecret: uint16,
    export nsk: uint16,
    export nenc: integer,
}

function (kem: &DhKEM).extract_and_expand(dh_key: [byte], kem_context: [byte]) -> ([byte], Error) {
    let suite_id = byteorder::be_append_uint16("KEM" as [byte], kem.id_field)
    let (eae_prk, err) = kem.kdf.labeled_extract(suite_id, nil, "eae_prk", dh_key)
    if err != nil {
        return (nil, err)
    }
    return kem.kdf.labeled_expand(suite_id, eae_prk, "shared_secret", kem_context, kem.nsecret)
}

export function (kem: &DhKEM).id() -> uint16 {
    return kem.id_field
}

function (kem: &DhKEM).enc_size() -> integer {
    return kem.nenc
}

let dh_kemp256 = &DhKEM { kdf: hkdfsha256(), id_field: 0x0010, curve: ecdh::p256(), nsecret: 32, nsk: 32, nenc: 65 }

let dh_kemp384 = &DhKEM { kdf: hkdfsha384(), id_field: 0x0011, curve: ecdh::p384(), nsecret: 48, nsk: 48, nenc: 97 }

let dh_kemp521 = &DhKEM { kdf: hkdfsha512(), id_field: 0x0012, curve: ecdh::p521(), nsecret: 64, nsk: 66, nenc: 133 }

let dh_kemx25519 = &DhKEM { kdf: hkdfsha256(), id_field: 0x0020, curve: ecdh::x25519(), nsecret: 32, nsk: 32, nenc: 32 }

// dhkem returns a KEM implementing one of
// - DHKEM(P-256, HKDF-SHA256)
// - DHKEM(P-384, HKDF-SHA384)
// - DHKEM(P-521, HKDF-SHA512)
// - DHKEM(X25519, HKDF-SHA256)
// depending on curve.
export function dhkem(curve: ecdh::Curve) -> KEM {
    when curve is {
        ecdh::p256() => {
            return dh_kemp256
        }
        ecdh::p384() => {
            return dh_kemp384
        }
        ecdh::p521() => {
            return dh_kemp521
        }
        ecdh::x25519() => {
            return dh_kemx25519
        }
        _ => {
            return UnsupportedCurveKEM {}
        }
    }
}

struct UnsupportedCurveKEM {}

export function (UnsupportedCurveKEM).id() -> uint16 {
    return 0
}

export function (UnsupportedCurveKEM).generate_key() -> (PrivateKey, Error) {
    return (nil, errors::new("unsupported curve"))
}

export function (UnsupportedCurveKEM).new_public_key(_: [byte]) -> (PublicKey, Error) {
    return (nil, errors::new("unsupported curve"))
}

export function (UnsupportedCurveKEM).new_private_key(_: [byte]) -> (PrivateKey, Error) {
    return (nil, errors::new("unsupported curve"))
}

export function (UnsupportedCurveKEM).derive_key_pair(_: [byte]) -> (PrivateKey, Error) {
    return (nil, errors::new("unsupported curve"))
}

function (UnsupportedCurveKEM).enc_size() -> integer {
    return 0
}

struct DhKEMPublicKey {
    kem_field: &DhKEM,
    pub: &ecdh::PublicKey,
}

// new_dhkem_public_key returns a PublicKey implementing
// - DHKEM(P-256, HKDF-SHA256)
// - DHKEM(P-384, HKDF-SHA384)
// - DHKEM(P-521, HKDF-SHA512)
// - DHKEM(X25519, HKDF-SHA256)
// depending on the underlying curve of pub (`ecdh::x25519`, `ecdh::p256`,
// `ecdh::p384`, or `ecdh::p521`).
// This function is meant for applications that already have an instantiated
// crypto/ecdh public key. Otherwise, applications should use the
// `KEM.new_public_key` method of `dhkem`.
export function new_dhkem_public_key(mutable pub: &ecdh::PublicKey) -> (PublicKey, Error) {
    let (kem, ok) = try_as<&DhKEM>(dhkem(pub.curve()))
    if not ok {
        return (nil, errors::new("unsupported curve"))
    }
    return (&DhKEMPublicKey { kem_field: kem, pub: pub }, nil)
}

export function (kem: &DhKEM).new_public_key(data: [byte]) -> (PublicKey, Error) {
    let (pub, err) = kem.curve.new_public_key(data)
    if err != nil {
        return (nil, err)
    }
    return new_dhkem_public_key(pub)
}

export function (pk: &DhKEMPublicKey).kem() -> KEM {
    return pk.kem_field
}

export function (mutable pk: &DhKEMPublicKey).bytes() -> [byte] {
    return pk.pub.bytes()
}

// testing_only_generate_key is only used during testing, to provide
// a fixed test key to use when checking the RFC 9180 vectors.
let mutable testing_only_generate_key: () -> &ecdh::PrivateKey

function (mutable pk: &DhKEMPublicKey).encap() -> ([byte], [byte], Error) {
    let mutable shared_secret: [byte] = nil
    let mutable err: Error = nil
    let mutable priv_eph: &ecdh::PrivateKey = nil
    (priv_eph, err) = pk.pub.curve().generate_key(rand::reader)
    if err != nil {
        return (nil, nil, err)
    }
    if testing_only_generate_key != nil {
        priv_eph = testing_only_generate_key()
    }
    let mutable dh_val: [byte] = nil
    (dh_val, err) = priv_eph.ecdh(pk.pub)
    if err != nil {
        return (nil, nil, err)
    }
    let enc_pub_eph = priv_eph.public_key().bytes()
    let enc_pub_recip = pk.pub.bytes()
    let kem_context = enc_pub_eph.extend(enc_pub_recip)
    (shared_secret, err) = pk.kem_field.extract_and_expand(dh_val, kem_context)
    if err != nil {
        return (nil, nil, err)
    }
    return (shared_secret, enc_pub_eph, nil)
}

struct DhKEMPrivateKey {
    kem_field: &DhKEM,
    priv: ecdh::KeyExchanger,
}

// new_dhkem_private_key returns a PrivateKey implementing
// - DHKEM(P-256, HKDF-SHA256)
// - DHKEM(P-384, HKDF-SHA384)
// - DHKEM(P-521, HKDF-SHA512)
// - DHKEM(X25519, HKDF-SHA256)
// depending on the underlying curve of priv (`ecdh::x25519`, `ecdh::p256`,
// `ecdh::p384`, or `ecdh::p521`).
// This function is meant for applications that already have an instantiated
// crypto/ecdh private key, or another implementation of a `ecdh::KeyExchanger`
// (e.g. a hardware key). Otherwise, applications should use the
// `KEM.new_private_key` method of `dhkem`.
export function new_dhkem_private_key(priv: ecdh::KeyExchanger) -> (PrivateKey, Error) {
    let (kem, ok) = try_as<&DhKEM>(dhkem(priv.curve()))
    if not ok {
        return (nil, errors::new("unsupported curve"))
    }
    return (&DhKEMPrivateKey { kem_field: kem, priv: priv }, nil)
}

export function (kem: &DhKEM).generate_key() -> (PrivateKey, Error) {
    let (priv, err) = kem.curve.generate_key(rand::reader)
    if err != nil {
        return (nil, err)
    }
    return new_dhkem_private_key(priv)
}

export function (kem: &DhKEM).new_private_key(ikm: [byte]) -> (PrivateKey, Error) {
    let (priv, err) = kem.curve.new_private_key(ikm)
    if err != nil {
        return (nil, err)
    }
    return new_dhkem_private_key(priv)
}

export function (mutable kem: &DhKEM).derive_key_pair(ikm: [byte]) -> (PrivateKey, Error) {
    let suite_id = byteorder::be_append_uint16("KEM" as [byte], kem.id_field)
    let (prk, err) = kem.kdf.labeled_extract(suite_id, nil, "dkp_prk", ikm)
    if err != nil {
        return (nil, err)
    }
    if kem == dh_kemx25519 {
        let (s, err) = kem.kdf.labeled_expand(suite_id, prk, "sk", nil, kem.nsk)
        if err != nil {
            return (nil, err)
        }
        return kem.new_private_key(s)
    }
    let mutable counter: uint8 = 0
    while counter < 4 {
        let (mutable s, mutable err) = kem.kdf.labeled_expand(suite_id, prk, "candidate", [counter], kem.nsk)
        if err != nil {
            return (nil, err)
        }
        if kem == dh_kemp521 {
            s[0] &= 0x01
        }
        let mutable r: PrivateKey = nil
        (r, err) = kem.new_private_key(s)
        if err != nil {
            counter += 1
            continue
        }
        return (r, nil)
    }
    panic("chance of four rejections is < 2^-128")
}

export function (k: &DhKEMPrivateKey).kem() -> KEM {
    return k.kem_field
}

export function (k: &DhKEMPrivateKey).bytes() -> ([byte], Error) {
    let (mutable priv, ok) = try_as<&ecdh::PrivateKey>(k.priv)
    if not ok {
        return (nil, errors::new("ecdh: private key does not support Bytes"))
    }
    if k.kem_field == dh_kemx25519 {
        let mutable b = priv.bytes()
        b[0] &= 248
        b[31] &= 127
        b[31] |= 64
        return (b, nil)
    }
    return (priv.bytes(), nil)
}

export function (k: &DhKEMPrivateKey).public_key() -> PublicKey {
    return &DhKEMPublicKey { kem_field: k.kem_field, pub: k.priv.public_key() }
}

function (mutable k: &DhKEMPrivateKey).decap(enc_pub_eph: [byte]) -> ([byte], Error) {
    let (pub_eph, mutable err) = k.priv.curve().new_public_key(enc_pub_eph)
    if err != nil {
        return (nil, err)
    }
    let mutable dh_val: [byte] = nil
    (dh_val, err) = k.priv.ecdh(pub_eph)
    if err != nil {
        return (nil, err)
    }
    let kem_context = slices::clip(enc_pub_eph).extend(k.priv.public_key().bytes())
    return k.kem_field.extract_and_expand(dh_val, kem_context)
}
