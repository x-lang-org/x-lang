// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/ed25519/ed25519.go
module ed25519

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.drbg
import crypto.internal.fips140.edwards25519
import crypto.internal.fips140.sha512
import errors
import strconv

const SEED_SIZE = 32

const PUBLIC_KEY_SIZE = 32

const PRIVATE_KEY_SIZE = SEED_SIZE + PUBLIC_KEY_SIZE

const SIGNATURE_SIZE = 64

const SHA512_SIZE = 64

export struct PrivateKey {
    seed_field: [byte; SEED_SIZE],
    pub: [byte; PUBLIC_KEY_SIZE],
    s: edwards25519::Scalar,
    prefix: [byte; SHA512_SIZE / 2],
}

export function (priv: &PrivateKey).bytes() -> [byte] {
    let mutable k = ([byte])::with_capacity(PRIVATE_KEY_SIZE)
    k = k.extend(priv.seed_field[..])
    k = k.extend(priv.pub[..])
    return k
}

export function (priv: &PrivateKey).seed() -> [byte] {
    let seed = priv.seed_field
    return seed[..]
}

export function (priv: &PrivateKey).public_key() -> [byte] {
    let pub = priv.pub
    return pub[..]
}

export struct PublicKey {
    a: edwards25519::Point,
    a_bytes: [byte; 32],
}

export function (pub: &PublicKey).bytes() -> [byte] {
    let a = pub.a_bytes
    return a[..]
}

// generate_key generates a new Ed25519 private key pair.
export function generate_key() -> (&PrivateKey, Error) {
    let priv = &PrivateKey {}
    return generate_key_inner(priv)
}

function generate_key_inner(priv: &PrivateKey) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    drbg::read(priv.seed_field[..])
    precompute_private_key(priv)
    fips_pct(priv)
    return (priv, nil)
}

export function new_private_key_from_seed(seed: [byte]) -> (&PrivateKey, Error) {
    let priv = &PrivateKey {}
    return new_private_key_from_seed_inner(priv, seed)
}

function new_private_key_from_seed_inner(priv: &PrivateKey, seed: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    {
        let l = seed.length()
        if l != SEED_SIZE {
            return (nil, errors::new("ed25519: bad seed length: " + strconv::itoa(l)))
        }
    }
    priv.seed_field[..].copy_from(seed)
    precompute_private_key(priv)
    return (priv, nil)
}

function precompute_private_key(mutable priv: &PrivateKey) {
    let mutable hs = sha512::new()
    hs.write(priv.seed_field[..])
    let h = hs.sum(([byte])::with_capacity(SHA512_SIZE))
    let (s, err) = priv.s.set_bytes_with_clamping(h[..<32])
    if err != nil {
        panic("ed25519: internal error: setting scalar failed")
    }
    let mutable a = (&edwards25519::Point {}).scalar_base_mult(s)
    priv.pub[..].copy_from(a.bytes())
    priv.prefix[..].copy_from(h[32..])
}

export function new_private_key(priv: [byte]) -> (&PrivateKey, Error) {
    let p = &PrivateKey {}
    return new_private_key_inner(p, priv)
}

function new_private_key_inner(mutable priv: &PrivateKey, priv_bytes: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
    fips140::record_approved()
    {
        let l = priv_bytes.length()
        if l != PRIVATE_KEY_SIZE {
            return (nil, errors::new("ed25519: bad private key length: " + strconv::itoa(l)))
        }
    }
    priv.seed_field[..].copy_from(priv_bytes[..<32])
    let mutable hs = sha512::new()
    hs.write(priv.seed_field[..])
    let h = hs.sum(([byte])::with_capacity(SHA512_SIZE))
    {
        let (_, err) = priv.s.set_bytes_with_clamping(h[..<32])
        if err != nil {
            panic("ed25519: internal error: setting scalar failed")
        }
    }
    priv.pub[..].copy_from(priv_bytes[32..])
    priv.prefix[..].copy_from(h[32..])
    return (priv, nil)
}

export function new_public_key(pub: [byte]) -> (&PublicKey, Error) {
    let p = &PublicKey {}
    return new_public_key_inner(p, pub)
}

function new_public_key_inner(mutable pub: &PublicKey, pub_bytes: [byte]) -> (&PublicKey, Error) {
    {
        let l = pub_bytes.length()
        if l != PUBLIC_KEY_SIZE {
            return (nil, errors::new("ed25519: bad public key length: " + strconv::itoa(l)))
        }
    }
    {
        let (_, err) = pub.a.set_bytes(pub_bytes)
        if err != nil {
            return (nil, errors::new("ed25519: bad public key"))
        }
    }
    pub.a_bytes[..].copy_from(pub_bytes)
    return (pub, nil)
}

// DOM_PREFIX_PURE is empty for pure Ed25519.
const DOM_PREFIX_PURE = ""

// DOM_PREFIX_PH is dom2(phflag=1) for Ed25519ph. It must be followed by the
// uint8-length prefixed context.
const DOM_PREFIX_PH = "SigEd25519 no Ed25519 collisions\x01"

// DOM_PREFIX_CTX is dom2(phflag=0) for Ed25519ctx. It must be followed by the
// uint8-length prefixed context.
const DOM_PREFIX_CTX = "SigEd25519 no Ed25519 collisions\x00"

export function sign(priv: &PrivateKey, message: [byte]) -> [byte] {
    let signature = ([byte])::with_length(SIGNATURE_SIZE)
    return sign_inner(signature, priv, message)
}

function sign_inner(signature: [byte], priv: &PrivateKey, message: [byte]) -> [byte] {
    fips_self_test()
    fips140::record_approved()
    return sign_with_dom(signature, priv, message, DOM_PREFIX_PURE, "")
}

export function sign_ph(priv: &PrivateKey, message: [byte], context: string) -> ([byte], Error) {
    let signature = ([byte])::with_length(SIGNATURE_SIZE)
    return sign_ph_inner(signature, priv, message, context)
}

function sign_ph_inner(signature: [byte], priv: &PrivateKey, message: [byte], context: string) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    {
        let l = message.length()
        if l != SHA512_SIZE {
            return (nil, errors::new("ed25519: bad Ed25519ph message hash length: " + strconv::itoa(l)))
        }
    }
    {
        let l = context.length()
        if l > 255 {
            return (nil, errors::new("ed25519: bad Ed25519ph context length: " + strconv::itoa(l)))
        }
    }
    return (sign_with_dom(signature, priv, message, DOM_PREFIX_PH, context), nil)
}

export function sign_ctx(priv: &PrivateKey, message: [byte], context: string) -> ([byte], Error) {
    let signature = ([byte])::with_length(SIGNATURE_SIZE)
    return sign_ctx_inner(signature, priv, message, context)
}

function sign_ctx_inner(signature: [byte], priv: &PrivateKey, message: [byte], context: string) -> ([byte], Error) {
    fips_self_test()
    fips140::record_non_approved()
    {
        let l = context.length()
        if l > 255 {
            return (nil, errors::new("ed25519: bad Ed25519ctx context length: " + strconv::itoa(l)))
        }
    }
    return (sign_with_dom(signature, priv, message, DOM_PREFIX_CTX, context), nil)
}

function sign_with_dom(signature: [byte], mutable priv: &PrivateKey, message: [byte], dom_prefix: string, context: string) -> [byte] {
    let mutable mh = sha512::new()
    if dom_prefix != DOM_PREFIX_PURE {
        mh.write(dom_prefix as [byte])
        mh.write([context.length() as byte])
        mh.write(context as [byte])
    }
    mh.write(priv.prefix[..])
    mh.write(message)
    let mutable message_digest = ([byte])::with_capacity(SHA512_SIZE)
    message_digest = mh.sum(message_digest)
    let (r, mutable err) = edwards25519::new_scalar().set_uniform_bytes(message_digest)
    if err != nil {
        panic("ed25519: internal error: setting scalar failed")
    }
    let mutable r_1 = (&edwards25519::Point {}).scalar_base_mult(r)
    let mutable kh = sha512::new()
    if dom_prefix != DOM_PREFIX_PURE {
        kh.write(dom_prefix as [byte])
        kh.write([context.length() as byte])
        kh.write(context as [byte])
    }
    kh.write(r_1.bytes())
    kh.write(priv.pub[..])
    kh.write(message)
    let mutable hram_digest = ([byte])::with_capacity(SHA512_SIZE)
    hram_digest = kh.sum(hram_digest)
    let mutable k: &edwards25519::Scalar = nil
    (k, err) = edwards25519::new_scalar().set_uniform_bytes(hram_digest)
    if err != nil {
        panic("ed25519: internal error: setting scalar failed")
    }
    let mutable s = edwards25519::new_scalar().multiply_add(k, &priv.s, r)
    signature[..<32].copy_from(r_1.bytes())
    signature[32..].copy_from(s.bytes())
    return signature
}

export function verify(pub: &PublicKey, message: [byte], sig: [byte]) -> Error {
    return verify_inner(pub, message, sig)
}

function verify_inner(pub: &PublicKey, message: [byte], sig: [byte]) -> Error {
    fips_self_test()
    fips140::record_approved()
    return verify_with_dom(pub, message, sig, DOM_PREFIX_PURE, "")
}

export function verify_ph(pub: &PublicKey, message: [byte], sig: [byte], context: string) -> Error {
    fips_self_test()
    fips140::record_approved()
    {
        let l = message.length()
        if l != SHA512_SIZE {
            return errors::new("ed25519: bad Ed25519ph message hash length: " + strconv::itoa(l))
        }
    }
    {
        let l = context.length()
        if l > 255 {
            return errors::new("ed25519: bad Ed25519ph context length: " + strconv::itoa(l))
        }
    }
    return verify_with_dom(pub, message, sig, DOM_PREFIX_PH, context)
}

export function verify_ctx(pub: &PublicKey, message: [byte], sig: [byte], context: string) -> Error {
    fips_self_test()
    fips140::record_non_approved()
    {
        let l = context.length()
        if l > 255 {
            return errors::new("ed25519: bad Ed25519ctx context length: " + strconv::itoa(l))
        }
    }
    return verify_with_dom(pub, message, sig, DOM_PREFIX_CTX, context)
}

function verify_with_dom(mutable pub: &PublicKey, message: [byte], sig: [byte], dom_prefix: string, context: string) -> Error {
    {
        let l = sig.length()
        if l != SIGNATURE_SIZE {
            return errors::new("ed25519: bad signature length: " + strconv::itoa(l))
        }
    }
    if sig[63] & 224 != 0 {
        return errors::new("ed25519: invalid signature")
    }
    let mutable kh = sha512::new()
    if dom_prefix != DOM_PREFIX_PURE {
        kh.write(dom_prefix as [byte])
        kh.write([context.length() as byte])
        kh.write(context as [byte])
    }
    kh.write(sig[..<32])
    kh.write(pub.a_bytes[..])
    kh.write(message)
    let mutable hram_digest = ([byte])::with_capacity(SHA512_SIZE)
    hram_digest = kh.sum(hram_digest)
    let (k, mutable err) = edwards25519::new_scalar().set_uniform_bytes(hram_digest)
    if err != nil {
        panic("ed25519: internal error: setting scalar failed")
    }
    let mutable s: &edwards25519::Scalar = nil
    (s, err) = edwards25519::new_scalar().set_canonical_bytes(sig[32..])
    if err != nil {
        return errors::new("ed25519: invalid signature")
    }
    let minus_a = (&edwards25519::Point {}).negate(&pub.a)
    let mutable r = (&edwards25519::Point {}).var_time_double_scalar_base_mult(k, minus_a, s)
    if not bytes::equal(sig[..<32], r.bytes()) {
        return errors::new("ed25519: invalid signature")
    }
    return nil
}
