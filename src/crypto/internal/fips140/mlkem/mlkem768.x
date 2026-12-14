// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mlkem implements the quantum-resistant key encapsulation method
// ML-KEM (formerly known as Kyber), as specified in [NIST FIPS 203].
//
// [NIST FIPS 203]: https://doi.org/10.6028/NIST.FIPS.203

// Translated from go1.27.5 src/crypto/internal/fips140/mlkem/mlkem768.go
module mlkem

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.drbg
import crypto.internal.fips140.sha3
import crypto.internal.fips140.subtle
import errors

// ML-KEM global constants.
const N = 256

const Q = 3329

// encodingSizeX is the byte size of a ringElement or nttElement encoded
// by ByteEncode_X (FIPS 203, Algorithm 5).
const ENCODING_SIZE12 = N * 12 / 8

const ENCODING_SIZE11 = N * 11 / 8

const ENCODING_SIZE10 = N * 10 / 8

const ENCODING_SIZE5 = N * 5 / 8

const ENCODING_SIZE4 = N * 4 / 8

const ENCODING_SIZE1 = N * 1 / 8

const MESSAGE_SIZE = ENCODING_SIZE1

export const SHARED_KEY_SIZE = 32

export const SEED_SIZE = 32 + 32

const K = 3

export const CIPHERTEXT_SIZE768 = K * ENCODING_SIZE10 + ENCODING_SIZE4

export const ENCAPSULATION_KEY_SIZE768 = K * ENCODING_SIZE12 + 32

const DECAPSULATION_KEY_SIZE768 = K * ENCODING_SIZE12 + ENCAPSULATION_KEY_SIZE768 + 32 + 32

const K1024 = 4

export const CIPHERTEXT_SIZE1024 = K1024 * ENCODING_SIZE11 + ENCODING_SIZE5

export const ENCAPSULATION_KEY_SIZE1024 = K1024 * ENCODING_SIZE12 + 32

const DECAPSULATION_KEY_SIZE1024 = K1024 * ENCODING_SIZE12 + ENCAPSULATION_KEY_SIZE1024 + 32 + 32

// A DecapsulationKey768 is the secret key used to decapsulate a shared key from a
// ciphertext. It includes various precomputed values.
export struct DecapsulationKey768 {
    d: [byte; 32],
    z: [byte; 32],
    ρ: [byte; 32],
    h: [byte; 32],
    encryption_key: EncryptionKey,
    decryption_key: DecryptionKey,
}

// DecapsulationKey768.bytes returns the decapsulation key as a 64-byte seed in the "d || z" form.
// The decapsulation key must be kept secret.
export function (dk: &DecapsulationKey768).bytes() -> [byte] {
    let b: [byte; SEED_SIZE] = ([byte; 64])::zero()
    b[..].copy_from(dk.d[..])
    b[32..].copy_from(dk.z[..])
    return b[..]
}

// testing_only_expanded_bytes768 returns the decapsulation key as a byte slice
// using the full expanded NIST encoding.
// This should only be used for ACVP testing. For all other purposes prefer
// the Bytes method that returns the (much smaller) seed.
export function testing_only_expanded_bytes768(dk: &DecapsulationKey768) -> [byte] {
    let mutable b = ([byte])::with_capacity(DECAPSULATION_KEY_SIZE768)
    for i in 0..<dk.decryption_key.s.length() {
        b = poly_byte_encode(b, dk.decryption_key.s[i])
    }
    for i in 0..<dk.encryption_key.t.length() {
        b = poly_byte_encode(b, dk.encryption_key.t[i])
    }
    b = b.extend(dk.ρ[..])
    b = b.extend(dk.h[..])
    b = b.extend(dk.z[..])
    return b
}

// DecapsulationKey768.encapsulation_key returns the public encapsulation key necessary to produce
// ciphertexts.
export function (dk: &DecapsulationKey768).encapsulation_key() -> &EncapsulationKey768 {
    return &EncapsulationKey768 { ρ: dk.ρ, h: dk.h, encryption_key: dk.encryption_key }
}

// An EncapsulationKey768 is the public key used to produce ciphertexts to be
// decapsulated by the corresponding `DecapsulationKey768`.
export struct EncapsulationKey768 {
    ρ: [byte; 32],
    h: [byte; 32],
    encryption_key: EncryptionKey,
}

// EncapsulationKey768.bytes returns the encapsulation key as a byte slice.
export function (mutable ek: &EncapsulationKey768).bytes() -> [byte] {
    let b = ([byte])::with_capacity(ENCAPSULATION_KEY_SIZE768)
    return ek.bytes_inner(b)
}

function (ek: &EncapsulationKey768).bytes_inner(mutable b: [byte]) -> [byte] {
    for i in 0..<ek.encryption_key.t.length() {
        b = poly_byte_encode(b, ek.encryption_key.t[i])
    }
    b = b.extend(ek.ρ[..])
    return b
}

// EncryptionKey is the parsed and expanded form of a PKE encryption key.
struct EncryptionKey {
    t: [NttElement; K],
    a: [NttElement; K * K],
}

// DecryptionKey is the parsed and expanded form of a PKE decryption key.
struct DecryptionKey {
    s: [NttElement; K],
}

// generate_key768 generates a new decapsulation key, drawing random bytes from
// a DRBG. The decapsulation key must be kept secret.
export function generate_key768() -> (&DecapsulationKey768, Error) {
    let dk = &DecapsulationKey768 {}
    return generate_key(dk)
}

function generate_key(dk: &DecapsulationKey768) -> (&DecapsulationKey768, Error) {
    fips_self_test()
    let mutable d: [byte; 32] = ([byte; 32])::zero()
    drbg::read(d[..])
    let mutable z: [byte; 32] = ([byte; 32])::zero()
    drbg::read(z[..])
    kem_key_gen(dk, &d, &z)
    fips140::pct("ML-KEM PCT", function() -> Error {
        return kem_pct(dk)
    })
    fips140::record_approved()
    return (dk, nil)
}

// generate_key_internal768 is a derandomized version of GenerateKey768,
// exclusively for use in tests.
export function generate_key_internal768(d: &[byte; 32], z: &[byte; 32]) -> &DecapsulationKey768 {
    fips_self_test()
    let dk = &DecapsulationKey768 {}
    kem_key_gen(dk, d, z)
    return dk
}

// new_decapsulation_key768 parses a decapsulation key from a 64-byte
// seed in the "d || z" form. The seed must be uniformly random.
export function new_decapsulation_key768(seed: [byte]) -> (&DecapsulationKey768, Error) {
    let dk = &DecapsulationKey768 {}
    return new_key_from_seed(dk, seed)
}

function new_key_from_seed(dk: &DecapsulationKey768, seed: [byte]) -> (&DecapsulationKey768, Error) {
    fips_self_test()
    if seed.length() != SEED_SIZE {
        return (nil, errors::new("mlkem: invalid seed length"))
    }
    let d = seed[..<32] as &[byte; 32]
    let z = seed[32..] as &[byte; 32]
    kem_key_gen(dk, d, z)
    fips140::record_approved()
    return (dk, nil)
}

// testing_only_new_decapsulation_key768 parses a decapsulation key from its expanded NIST format.
// Bytes() must not be called on the returned key, as it will not produce the
// original seed.
// This function should only be used for ACVP testing. Prefer NewDecapsulationKey768 for all
// other purposes.
export function testing_only_new_decapsulation_key768(mutable b: [byte]) -> (&DecapsulationKey768, Error) {
    if b.length() != DECAPSULATION_KEY_SIZE768 {
        return (nil, errors::new("mlkem: invalid NIST decapsulation key length"))
    }
    let mutable dk = &DecapsulationKey768 {}
    for i in 0..<dk.decryption_key.s.length() {
        let mutable err: Error = nil
        (dk.decryption_key.s[i], err) = poly_byte_decode<NttElement>(b[..<ENCODING_SIZE12])
        if err != nil {
            return (nil, errors::new("mlkem: invalid secret key encoding"))
        }
        b = b[ENCODING_SIZE12..]
    }
    let (ek, err) = new_encapsulation_key768(b[..<ENCAPSULATION_KEY_SIZE768])
    if err != nil {
        return (nil, err)
    }
    dk.ρ = ek.ρ
    dk.h = ek.h
    dk.encryption_key = ek.encryption_key
    b = b[ENCAPSULATION_KEY_SIZE768..]
    if not bytes::equal(dk.h[..], b[..<32]) {
        return (nil, errors::new("mlkem: inconsistent H(ek) in encoded bytes"))
    }
    b = b[32..]
    dk.z[..].copy_from(b)
    drbg::read(dk.d[..])
    return (dk, nil)
}

// kem_key_gen generates a decapsulation key.
// It implements ML-KEM.KeyGen_internal according to FIPS 203, Algorithm 16, and
// K-PKE.KeyGen according to FIPS 203, Algorithm 13. The two are merged to save
// copies and allocations.
function kem_key_gen(mutable dk: &DecapsulationKey768, d: &[byte; 32], z: &[byte; 32]) {
    dk.d = *d
    dk.z = *z
    let mutable g = sha3::new512()
    g.write(d[..])
    g.write([K])
    let g_1 = g.sum(([byte])::with_capacity(64))
    let ρ = g_1[..<32]
    let σ = g_1[32..]
    dk.ρ = ρ as [byte; 32]
    let mutable a = &dk.encryption_key.a
    {
        let mutable i = 0 as byte
        while i < K {
            {
                let mutable j = 0 as byte
                while j < K {
                    a[i * K + j] = sample_ntt(ρ, j, i)
                    j += 1
                }
            }
            i += 1
        }
    }
    let mutable n: byte = 0
    let mutable s = &dk.decryption_key.s
    for i in 0..<s.length() {
        s[i] = ntt(sample_poly_cbd(σ, n))
        n += 1
    }
    let mutable e = ([NttElement])::with_length(K)
    for i in 0..<e.length() {
        e[i] = ntt(sample_poly_cbd(σ, n))
        n += 1
    }
    let mutable t = &dk.encryption_key.t
    for i in 0..<t.length() {
        t[i] = e[i]
        for j in 0..<s.length() {
            t[i] = poly_add(t[i], ntt_mul(a[i * K + j], s[j]))
        }
    }
    let mutable h = sha3::new256()
    let ek = dk.encapsulation_key().bytes()
    h.write(ek)
    h.sum(dk.h[..<0])
}

// kem_pct performs a Pairwise Consistency Test per FIPS 140-3 IG 10.3.A
// Additional Comment 1: "For key pairs generated for use with approved KEMs in
// FIPS 203, the PCT shall consist of applying the encapsulation key ek to
// encapsulate a shared secret K leading to ciphertext c, and then applying
// decapsulation key dk to retrieve the same shared secret K. The PCT passes if
// the two shared secret K values are equal. The PCT shall be performed either
// when keys are generated/imported, prior to the first exportation, or prior to
// the first operational use (if not exported before the first use)."
function kem_pct(mutable dk: &DecapsulationKey768) -> Error {
    let mutable ek = dk.encapsulation_key()
    let (k, c) = ek.encapsulate()
    let (k1, err) = dk.decapsulate(c)
    if err != nil {
        return err
    }
    if subtle::constant_time_compare(k, k1) != 1 {
        return errors::new("mlkem: PCT failed")
    }
    return nil
}

// EncapsulationKey768.encapsulate generates a shared key and an associated ciphertext from an
// encapsulation key, drawing random bytes from a DRBG.
// The shared key must be kept secret.
export function (mutable ek: &EncapsulationKey768).encapsulate() -> ([byte], [byte]) {
    let mutable cc: [byte; CIPHERTEXT_SIZE768] = ([byte; 1088])::zero()
    return ek.encapsulate_inner(&cc)
}

function (ek: &EncapsulationKey768).encapsulate_inner(cc: &[byte; CIPHERTEXT_SIZE768]) -> ([byte], [byte]) {
    fips_self_test()
    let mutable m: [byte; MESSAGE_SIZE] = ([byte; 32])::zero()
    drbg::read(m[..])
    fips140::record_approved()
    return kem_encaps(cc, ek, &m)
}

// EncapsulationKey768.encapsulate_internal is a derandomized version of Encapsulate, exclusively for
// use in tests.
export function (ek: &EncapsulationKey768).encapsulate_internal(m: &[byte; 32]) -> ([byte], [byte]) {
    fips_self_test()
    let cc = &([byte; CIPHERTEXT_SIZE768])::zero()
    return kem_encaps(cc, ek, m)
}

// kem_encaps generates a shared key and an associated ciphertext.
// It implements ML-KEM.Encaps_internal according to FIPS 203, Algorithm 17.
function kem_encaps(cc: &[byte; CIPHERTEXT_SIZE768], mutable ek: &EncapsulationKey768, m: &[byte; MESSAGE_SIZE]) -> ([byte], [byte]) {
    let mutable k: [byte] = nil
    let mutable c: [byte] = nil
    let mutable g = sha3::new512()
    g.write(m[..])
    g.write(ek.h[..])
    let g_1 = g.sum(nil)
    let mutable r: [byte] = nil
    (k, r) = (g_1[..<SHARED_KEY_SIZE], g_1[SHARED_KEY_SIZE..])
    c = pke_encrypt(cc, &ek.encryption_key, m, r)
    return (k, c)
}

// new_encapsulation_key768 parses an encapsulation key from its encoded form.
// If the encapsulation key is not valid, NewEncapsulationKey768 returns an error.
export function new_encapsulation_key768(encapsulation_key: [byte]) -> (&EncapsulationKey768, Error) {
    let ek = &EncapsulationKey768 {}
    return parse_ek(ek, encapsulation_key)
}

// parse_ek parses an encryption key from its encoded form.
// It implements the initial stages of K-PKE.Encrypt according to FIPS 203,
// Algorithm 14.
function parse_ek(mutable ek: &EncapsulationKey768, mutable ek_pke: [byte]) -> (&EncapsulationKey768, Error) {
    if ek_pke.length() != ENCAPSULATION_KEY_SIZE768 {
        return (nil, errors::new("mlkem: invalid encapsulation key length"))
    }
    let mutable h = sha3::new256()
    h.write(ek_pke)
    h.sum(ek.h[..<0])
    for i in 0..<ek.encryption_key.t.length() {
        let mutable err: Error = nil
        (ek.encryption_key.t[i], err) = poly_byte_decode<NttElement>(ek_pke[..<ENCODING_SIZE12])
        if err != nil {
            return (nil, err)
        }
        ek_pke = ek_pke[ENCODING_SIZE12..]
    }
    ek.ρ[..].copy_from(ek_pke)
    {
        let mutable i = 0 as byte
        while i < K {
            {
                let mutable j = 0 as byte
                while j < K {
                    ek.encryption_key.a[i * K + j] = sample_ntt(ek.ρ[..], j, i)
                    j += 1
                }
            }
            i += 1
        }
    }
    return (ek, nil)
}

// pke_encrypt encrypt a plaintext message.
// It implements K-PKE.Encrypt according to FIPS 203, Algorithm 14, although the
// computation of t and AT is done in parseEK.
function pke_encrypt(cc: &[byte; CIPHERTEXT_SIZE768], ex: &EncryptionKey, m: &[byte; MESSAGE_SIZE], rnd: [byte]) -> [byte] {
    let mutable n: byte = 0
    let mutable r = ([NttElement])::with_length(K)
    let mutable e1 = ([RingElement])::with_length(K)
    for i in 0..<r.length() {
        r[i] = ntt(sample_poly_cbd(rnd, n))
        n += 1
    }
    for i in 0..<e1.length() {
        e1[i] = sample_poly_cbd(rnd, n)
        n += 1
    }
    let e2 = sample_poly_cbd(rnd, n)
    let mutable u = ([RingElement])::with_length(K)
    for i in 0..<u.length() {
        let mutable u_hat: NttElement = NttElement::zero()
        for j in 0..<r.length() {
            u_hat = poly_add(u_hat, ntt_mul(ex.a[j * K + i], r[j]))
        }
        u[i] = poly_add(e1[i], inverse_ntt(u_hat))
    }
    let μ = ring_decode_and_decompress1(m)
    let mutable v_ntt: NttElement = NttElement::zero()
    for i in 0..<ex.t.length() {
        v_ntt = poly_add(v_ntt, ntt_mul(ex.t[i], r[i]))
    }
    let v = poly_add(poly_add(inverse_ntt(v_ntt), e2), μ)
    let mutable c = cc[..<0]
    for f in u {
        c = ring_compress_and_encode10(c, f)
    }
    c = ring_compress_and_encode4(c, v)
    return c
}

// DecapsulationKey768.decapsulate generates a shared key from a ciphertext and a decapsulation key.
// If the ciphertext is not valid, Decapsulate returns an error.
// The shared key must be kept secret.
export function (dk: &DecapsulationKey768).decapsulate(ciphertext: [byte]) -> ([byte], Error) {
    fips_self_test()
    if ciphertext.length() != CIPHERTEXT_SIZE768 {
        return (nil, errors::new("mlkem: invalid ciphertext length"))
    }
    let c = ciphertext as &[byte; CIPHERTEXT_SIZE768]
    return (kem_decaps(dk, c), nil)
}

let mutable testing_only_rejection_outcome: (integer) -> unit

// kem_decaps produces a shared key from a ciphertext.
// It implements ML-KEM.Decaps_internal according to FIPS 203, Algorithm 18.
function kem_decaps(mutable dk: &DecapsulationKey768, c: &[byte; CIPHERTEXT_SIZE768]) -> [byte] {
    fips140::record_approved()
    let m = pke_decrypt(&dk.decryption_key, c)
    let mutable g = sha3::new512()
    g.write(m[..])
    g.write(dk.h[..])
    let g_1 = g.sum(([byte])::with_capacity(64))
    let kprime = g_1[..<SHARED_KEY_SIZE]
    let r = g_1[SHARED_KEY_SIZE..]
    let mutable j = sha3::new_shake256()
    j.write(dk.z[..])
    j.write(c[..])
    let kout = ([byte])::with_length(SHARED_KEY_SIZE)
    j.read(kout)
    let mutable cc: [byte; CIPHERTEXT_SIZE768] = ([byte; 1088])::zero()
    let c1 = pke_encrypt(&cc, &dk.encryption_key, m as &[byte; 32], r)
    if testing_only_rejection_outcome != nil {
        testing_only_rejection_outcome(subtle::constant_time_compare(c[..], c1))
    }
    subtle::constant_time_copy(subtle::constant_time_compare(c[..], c1), kout, kprime)
    return kout
}

// pke_decrypt decrypts a ciphertext.
// It implements K-PKE.Decrypt according to FIPS 203, Algorithm 15,
// although s is retained from kemKeyGen.
function pke_decrypt(dx: &DecryptionKey, c: &[byte; CIPHERTEXT_SIZE768]) -> [byte] {
    let mutable u = ([RingElement])::with_length(K)
    for i in 0..<u.length() {
        let b = c[ENCODING_SIZE10 * i..<ENCODING_SIZE10 * (i + 1)] as &[byte; ENCODING_SIZE10]
        u[i] = ring_decode_and_decompress10(b)
    }
    let b = c[ENCODING_SIZE10 * K..] as &[byte; ENCODING_SIZE4]
    let v = ring_decode_and_decompress4(b)
    let mutable mask: NttElement = NttElement::zero()
    for i in 0..<dx.s.length() {
        mask = poly_add(mask, ntt_mul(dx.s[i], ntt(u[i])))
    }
    let w = poly_sub(v, inverse_ntt(mask))
    return ring_compress_and_encode1(nil, w)
}
