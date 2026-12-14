// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mlkem implements the quantum-resistant key encapsulation method
// ML-KEM (formerly known as Kyber), as specified in [NIST FIPS 203].
//
// Most applications should use the ML-KEM-768 parameter set, as implemented by
// [DecapsulationKey768] and [EncapsulationKey768].
//
// [NIST FIPS 203]: https://doi.org/10.6028/NIST.FIPS.203

// Translated from go1.27.5 src/crypto/mlkem/mlkem.go
module mlkem

import crypto
import crypto.internal.fips140.mlkem

// SHARED_KEY_SIZE is the size of a shared key produced by ML-KEM.
export const SHARED_KEY_SIZE = 32

// SEED_SIZE is the size of a seed used to generate a decapsulation key.
export const SEED_SIZE = 64

// CIPHERTEXT_SIZE768 is the size of a ciphertext produced by ML-KEM-768.
export const CIPHERTEXT_SIZE768 = 1088

// ENCAPSULATION_KEY_SIZE768 is the size of an ML-KEM-768 encapsulation key.
export const ENCAPSULATION_KEY_SIZE768 = 1184

// CIPHERTEXT_SIZE1024 is the size of a ciphertext produced by ML-KEM-1024.
export const CIPHERTEXT_SIZE1024 = 1568

// ENCAPSULATION_KEY_SIZE1024 is the size of an ML-KEM-1024 encapsulation key.
export const ENCAPSULATION_KEY_SIZE1024 = 1568

// DecapsulationKey768 is the secret key used to decapsulate a shared key
// from a ciphertext. It includes various precomputed values.
export struct DecapsulationKey768 {
    key: &mlkem::DecapsulationKey768,
}

// generate_key768 generates a new decapsulation key, drawing random bytes from
// a secure source. The decapsulation key must be kept secret.
export function generate_key768() -> (&DecapsulationKey768, Error) {
    let (key, err) = mlkem::generate_key768()
    if err != nil {
        return (nil, err)
    }
    return (&DecapsulationKey768 { key: key }, nil)
}

// new_decapsulation_key768 expands a decapsulation key from a 64-byte seed in the
// "d || z" form. The seed must be uniformly random.
export function new_decapsulation_key768(seed: [byte]) -> (&DecapsulationKey768, Error) {
    let (key, err) = mlkem::new_decapsulation_key768(seed)
    if err != nil {
        return (nil, err)
    }
    return (&DecapsulationKey768 { key: key }, nil)
}

// DecapsulationKey768.bytes returns the decapsulation key as a 64-byte seed in the "d || z" form.
// The decapsulation key must be kept secret.
export function (mutable dk: &DecapsulationKey768).bytes() -> [byte] {
    return dk.key.bytes()
}

// DecapsulationKey768.decapsulate generates a shared key from a ciphertext and a decapsulation
// key. If the ciphertext is not the correct length, Decapsulate returns an
// error. A ciphertext that is the correct length but otherwise invalid will
// not return an error; instead, it will produce a shared key that does not
// match the sender's, according to FIPS 203.
// The shared key must be kept secret.
export function (mutable dk: &DecapsulationKey768).decapsulate(ciphertext: [byte]) -> ([byte], Error) {
    return dk.key.decapsulate(ciphertext)
}

// DecapsulationKey768.encapsulation_key returns the public encapsulation key necessary to produce
// ciphertexts.
export function (mutable dk: &DecapsulationKey768).encapsulation_key() -> &EncapsulationKey768 {
    return &EncapsulationKey768 { key: dk.key.encapsulation_key() }
}

// DecapsulationKey768.encapsulator returns the encapsulation key, like
// `DecapsulationKey768.encapsulation_key`.
// It implements `crypto::Decapsulator`.
export function (mutable dk: &DecapsulationKey768).encapsulator() -> crypto::Encapsulator {
    return dk.encapsulation_key()
}

// An EncapsulationKey768 is the public key used to produce ciphertexts to be
// decapsulated by the corresponding DecapsulationKey768.
export struct EncapsulationKey768 {
    key: &mlkem::EncapsulationKey768,
}

// new_encapsulation_key768 parses an encapsulation key from its encoded form. If
// the encapsulation key is not valid, NewEncapsulationKey768 returns an error.
export function new_encapsulation_key768(encapsulation_key: [byte]) -> (&EncapsulationKey768, Error) {
    let (key, err) = mlkem::new_encapsulation_key768(encapsulation_key)
    if err != nil {
        return (nil, err)
    }
    return (&EncapsulationKey768 { key: key }, nil)
}

// EncapsulationKey768.bytes returns the encapsulation key as a byte slice.
export function (mutable ek: &EncapsulationKey768).bytes() -> [byte] {
    return ek.key.bytes()
}

// EncapsulationKey768.encapsulate generates a shared key and an associated ciphertext from an
// encapsulation key, drawing random bytes from a secure source.
// The shared key must be kept secret.
// For testing, derandomized encapsulation is provided by the
// [crypto/mlkem/mlkemtest] package.
export function (mutable ek: &EncapsulationKey768).encapsulate() -> ([byte], [byte]) {
    return ek.key.encapsulate()
}

// DecapsulationKey1024 is the secret key used to decapsulate a shared key
// from a ciphertext. It includes various precomputed values.
export struct DecapsulationKey1024 {
    key: &mlkem::DecapsulationKey1024,
}

// generate_key1024 generates a new decapsulation key, drawing random bytes from
// a secure source. The decapsulation key must be kept secret.
export function generate_key1024() -> (&DecapsulationKey1024, Error) {
    let (key, err) = mlkem::generate_key1024()
    if err != nil {
        return (nil, err)
    }
    return (&DecapsulationKey1024 { key: key }, nil)
}

// new_decapsulation_key1024 expands a decapsulation key from a 64-byte seed in the
// "d || z" form. The seed must be uniformly random.
export function new_decapsulation_key1024(seed: [byte]) -> (&DecapsulationKey1024, Error) {
    let (key, err) = mlkem::new_decapsulation_key1024(seed)
    if err != nil {
        return (nil, err)
    }
    return (&DecapsulationKey1024 { key: key }, nil)
}

// DecapsulationKey1024.bytes returns the decapsulation key as a 64-byte seed in the "d || z" form.
// The decapsulation key must be kept secret.
export function (mutable dk: &DecapsulationKey1024).bytes() -> [byte] {
    return dk.key.bytes()
}

// DecapsulationKey1024.decapsulate generates a shared key from a ciphertext and a decapsulation
// key. If the ciphertext is not the correct length, Decapsulate returns an
// error. A ciphertext that is the correct length but otherwise invalid will
// not return an error; instead, it will produce a shared key that does not
// match the sender's, according to FIPS 203.
// The shared key must be kept secret.
export function (mutable dk: &DecapsulationKey1024).decapsulate(ciphertext: [byte]) -> ([byte], Error) {
    return dk.key.decapsulate(ciphertext)
}

// DecapsulationKey1024.encapsulation_key returns the public encapsulation key necessary to produce
// ciphertexts.
export function (mutable dk: &DecapsulationKey1024).encapsulation_key() -> &EncapsulationKey1024 {
    return &EncapsulationKey1024 { key: dk.key.encapsulation_key() }
}

// DecapsulationKey1024.encapsulator returns the encapsulation key, like
// `DecapsulationKey1024.encapsulation_key`.
// It implements `crypto::Decapsulator`.
export function (mutable dk: &DecapsulationKey1024).encapsulator() -> crypto::Encapsulator {
    return dk.encapsulation_key()
}

// An EncapsulationKey1024 is the public key used to produce ciphertexts to be
// decapsulated by the corresponding DecapsulationKey1024.
export struct EncapsulationKey1024 {
    key: &mlkem::EncapsulationKey1024,
}

// new_encapsulation_key1024 parses an encapsulation key from its encoded form. If
// the encapsulation key is not valid, NewEncapsulationKey1024 returns an error.
export function new_encapsulation_key1024(encapsulation_key: [byte]) -> (&EncapsulationKey1024, Error) {
    let (key, err) = mlkem::new_encapsulation_key1024(encapsulation_key)
    if err != nil {
        return (nil, err)
    }
    return (&EncapsulationKey1024 { key: key }, nil)
}

// EncapsulationKey1024.bytes returns the encapsulation key as a byte slice.
export function (mutable ek: &EncapsulationKey1024).bytes() -> [byte] {
    return ek.key.bytes()
}

// EncapsulationKey1024.encapsulate generates a shared key and an associated ciphertext from an
// encapsulation key, drawing random bytes from a secure source.
// The shared key must be kept secret.
// For testing, derandomized encapsulation is provided by the
// [crypto/mlkem/mlkemtest] package.
export function (mutable ek: &EncapsulationKey1024).encapsulate() -> ([byte], [byte]) {
    return ek.key.encapsulate()
}
