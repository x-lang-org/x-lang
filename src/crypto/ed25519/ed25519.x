// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ed25519 implements the Ed25519 signature algorithm. See
// https://ed25519.cr.yp.to/.
//
// These functions are also compatible with the “Ed25519” function defined in
// RFC 8032. However, unlike RFC 8032's formulation, this package's private key
// representation includes a public key suffix to make multiple signing
// operations with the same key more efficient. This package refers to the RFC
// 8032 private key as the “seed”.
//
// Operations involving private keys are implemented using constant-time
// algorithms.

// Translated from go1.27.5 src/crypto/ed25519/ed25519.go
module ed25519

import crypto
import crypto.internal.fips140.ed25519
import crypto.internal.fips140cache
import crypto.internal.fips140only
import crypto.internal.rand
import crypto.rand as cryptorand
import crypto.subtle
import errors
import internal.godebug
import io
import strconv

// PUBLIC_KEY_SIZE is the size, in bytes, of public keys as used in this package.
export const PUBLIC_KEY_SIZE = 32

// PRIVATE_KEY_SIZE is the size, in bytes, of private keys as used in this package.
export const PRIVATE_KEY_SIZE = 64

// SIGNATURE_SIZE is the size, in bytes, of signatures generated and verified by this package.
export const SIGNATURE_SIZE = 64

// SEED_SIZE is the size, in bytes, of private key seeds. These are the private key representations used by RFC 8032.
export const SEED_SIZE = 32

// PublicKey is the type of Ed25519 public keys.
export type PublicKey = [byte]

// PublicKey.equal reports whether pub and x have the same value.
export function (pub: PublicKey).equal(x: crypto::PublicKey) -> boolean {
    let (xx, ok) = try_as<PublicKey>(x)
    if not ok {
        return false
    }
    return subtle::constant_time_compare(pub, xx) == 1
}

// PrivateKey is the type of Ed25519 private keys. It implements `crypto::Signer`.
export type PrivateKey = [byte]

// PrivateKey.public returns the `PublicKey` corresponding to priv.
export function (priv: PrivateKey).public() -> crypto::PublicKey {
    let public_key = ([byte])::with_length(PUBLIC_KEY_SIZE)
    public_key.copy_from(priv[32..])
    return public_key as PublicKey
}

// PrivateKey.equal reports whether priv and x have the same value.
export function (priv: PrivateKey).equal(x: crypto::PrivateKey) -> boolean {
    let (xx, ok) = try_as<PrivateKey>(x)
    if not ok {
        return false
    }
    return subtle::constant_time_compare(priv, xx) == 1
}

// PrivateKey.seed returns the private key seed corresponding to priv. It is provided for
// interoperability with RFC 8032. RFC 8032's private keys correspond to seeds
// in this package.
export function (priv: PrivateKey).seed() -> [byte] {
    return ([byte])::with_capacity(SEED_SIZE).extend(priv[..<SEED_SIZE])
}

// private_key_cache uses a pointer to the first byte of underlying storage as a
// key, because `PrivateKey` is a slice header passed around by value.
let mutable private_key_cache = fips140cache::Cache<byte, ed25519::PrivateKey> {}

// PrivateKey.sign signs the given message with priv. rand is ignored and can be nil.
// If opts.HashFunc() is `crypto::SHA512`, the pre-hashed variant Ed25519ph is used
// and message is expected to be a SHA-512 hash, otherwise opts.HashFunc() must
// be [crypto.Hash](0) and the message must not be hashed, as Ed25519 performs two
// passes over messages to be signed.
// A value of type `Options` can be used as opts, or crypto.Hash(0) or
// crypto.SHA512 directly to select plain Ed25519 or Ed25519ph, respectively.
export function (mutable priv: PrivateKey).sign(rand: io::Reader, message: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    let mutable err: Error = nil
    let mutable k: &ed25519::PrivateKey = nil
    (k, err) = private_key_cache.get(&priv[0], function() -> (&ed25519::PrivateKey, Error) {
        return ed25519::new_private_key(priv)
    }, function(mutable k: &ed25519::PrivateKey) -> boolean {
        return subtle::constant_time_compare(priv, k.bytes()) == 1
    })
    if err != nil {
        return (nil, err)
    }
    let hash = opts.hash_func()
    let mutable context = ""
    {
        let (opts, ok) = try_as<&Options>(opts)
        if ok {
            context = opts.context
        }
    }
    when {
        hash == crypto::SHA512 => {
            return ed25519::sign_ph(k, message, context)
        }
        hash == 0 as crypto::Hash and context != "" => {
            if fips140only::enforced() {
                return (nil, errors::new("crypto/ed25519: use of Ed25519ctx is not allowed in FIPS 140-only mode"))
            }
            return ed25519::sign_ctx(k, message, context)
        }
        hash == 0 as crypto::Hash => {
            return (ed25519::sign(k, message), nil)
        }
        _ => {
            return (nil, errors::new("ed25519: expected opts.HashFunc() zero (unhashed message, for standard Ed25519) or SHA-512 (for Ed25519ph)"))
        }
    }
}

// Options can be used with `PrivateKey.sign` or `verify_with_options`
// to select Ed25519 variants.
export struct Options {
    export hash: crypto::Hash,
    export context: string,
}

// Options.hash_func returns o.Hash.
export function (o: &Options).hash_func() -> crypto::Hash {
    return o.hash
}

let mutable cryptocustomrand = godebug::new("cryptocustomrand")

// generate_key generates a public/private key pair using entropy from random.
// If random is nil, a secure random source is used. (Before Go 1.26, a custom
// [crypto/rand.Reader] was used if set by the application. That behavior can be
// restored with GODEBUG=cryptocustomrand=1. This setting will be removed in a
// future Go release. Instead, use [testing/cryptotest.SetGlobalRandom].)
// The output of this function is deterministic, and equivalent to reading
// `SEED_SIZE` bytes from random, and passing them to `new_key_from_seed`.
export function generate_key(mutable random: io::Reader) -> (PublicKey, PrivateKey, Error) {
    if random == nil {
        if cryptocustomrand.value() == "1" {
            random = cryptorand::reader
            if not rand::is_default_reader(random) {
                cryptocustomrand.inc_non_default()
            }
        } else {
            random = rand::reader
        }
    }
    if fips140only::enforced() and not fips140only::approved_random_reader(random) {
        return (nil, nil, errors::new("crypto/ed25519: only crypto/rand.Reader is allowed in FIPS 140-only mode"))
    }
    if rand::is_default_reader(random) {
        let (mutable private_key, err) = ed25519::generate_key()
        if err != nil {
            return (nil, nil, err)
        }
        let public_key = private_key.public_key() as PublicKey
        return (public_key, private_key.bytes() as PrivateKey, nil)
    }
    let seed = ([byte])::with_length(SEED_SIZE)
    {
        let (_, err) = io::read_full(random, seed)
        if err != nil {
            return (nil, nil, err)
        }
    }
    let private_key = new_key_from_seed(seed)
    let public_key = assert_as<PublicKey>(private_key.public())
    return (public_key, private_key, nil)
}

// new_key_from_seed calculates a private key from a seed. It will panic if
// seed.length() is not `SEED_SIZE`. This function is provided for interoperability
// with RFC 8032. RFC 8032's private keys correspond to seeds in this
// package.
export function new_key_from_seed(seed: [byte]) -> PrivateKey {
    let private_key = ([byte])::with_length(PRIVATE_KEY_SIZE)
    new_key_from_seed_inner(private_key, seed)
    return private_key
}

function new_key_from_seed_inner(private_key: [byte], seed: [byte]) {
    let (mutable k, err) = ed25519::new_private_key_from_seed(seed)
    if err != nil {
        panic("ed25519: bad seed length: " + strconv::itoa(seed.length()))
    }
    private_key.copy_from(k.bytes())
}

// sign signs the message with privateKey and returns a signature. It will
// panic if privateKey.length() is not `PRIVATE_KEY_SIZE`.
export function sign(private_key: PrivateKey, message: [byte]) -> [byte] {
    let signature = ([byte])::with_length(SIGNATURE_SIZE)
    sign_inner(signature, private_key, message)
    return signature
}

function sign_inner(signature: [byte], mutable private_key: PrivateKey, message: [byte]) {
    let (k, err) = private_key_cache.get(&private_key[0], function() -> (&ed25519::PrivateKey, Error) {
        return ed25519::new_private_key(private_key)
    }, function(mutable k: &ed25519::PrivateKey) -> boolean {
        return subtle::constant_time_compare(private_key, k.bytes()) == 1
    })
    if err != nil {
        panic("ed25519: bad private key: " + err.error())
    }
    let sig = ed25519::sign(k, message)
    signature.copy_from(sig)
}

// verify reports whether sig is a valid signature of message by publicKey. It
// will panic if publicKey.length() is not `PUBLIC_KEY_SIZE`.
// The inputs are not considered confidential, and may leak through timing side
// channels, or if an attacker has control of part of the inputs.
export function verify(public_key: PublicKey, message: [byte], sig: [byte]) -> boolean {
    return verify_with_options(public_key, message, sig, &Options { hash: 0 as crypto::Hash }) == nil
}

// verify_with_options reports whether sig is a valid signature of message by
// publicKey. A valid signature is indicated by returning a nil error. It will
// panic if publicKey.length() is not `PUBLIC_KEY_SIZE`.
// If opts.Hash is `crypto::SHA512`, the pre-hashed variant Ed25519ph is used and
// message is expected to be a SHA-512 hash, otherwise opts.Hash must be
// [crypto.Hash](0) and the message must not be hashed, as Ed25519 performs two
// passes over messages to be signed.
// The inputs are not considered confidential, and may leak through timing side
// channels, or if an attacker has control of part of the inputs.
export function verify_with_options(public_key: PublicKey, message: [byte], sig: [byte], opts: &Options) -> Error {
    {
        let l = public_key.length()
        if l != PUBLIC_KEY_SIZE {
            panic("ed25519: bad public key length: " + strconv::itoa(l))
        }
    }
    let (k, err) = ed25519::new_public_key(public_key)
    if err != nil {
        return err
    }
    when {
        opts.hash == crypto::SHA512 => {
            return ed25519::verify_ph(k, message, sig, opts.context)
        }
        opts.hash == 0 as crypto::Hash and opts.context != "" => {
            if fips140only::enforced() {
                return errors::new("crypto/ed25519: use of Ed25519ctx is not allowed in FIPS 140-only mode")
            }
            return ed25519::verify_ctx(k, message, sig, opts.context)
        }
        opts.hash == 0 as crypto::Hash => {
            return ed25519::verify(k, message, sig)
        }
        _ => {
            return errors::new("ed25519: expected opts.Hash zero (unhashed message, for standard Ed25519) or SHA-512 (for Ed25519ph)")
        }
    }
}
