// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/rsa/largeexponent.go
module rsa

import bytes
import crypto.internal.constanttime
import crypto.internal.fips140
import crypto.internal.fips140.bigmod
import crypto.internal.fips140.drbg
import crypto.internal.fips140.subtle
import errors
import hash
import io

// TestingOnlyLargeExponentPublicKey is a variant of `PublicKey` that supports
// large public exponents. It is only meant for supporting the full ACVP test
// suite, which unfortunately forces us to choose between a fixed exponent and
// the full (2¹⁶, 2²⁵⁶) range. This type must not be used in production code,
// nor for e values < 2³¹, which instead must use `PublicKey`.
export struct TestingOnlyLargeExponentPublicKey {
    export n: &bigmod::Modulus,
    export e: [byte],
}

export function (mutable pub: &TestingOnlyLargeExponentPublicKey).size() -> integer {
    return (pub.n.bit_len() + 7) / 8
}

function check_large_exponent_public_key(mutable pub: &TestingOnlyLargeExponentPublicKey) -> Error {
    if pub.n == nil {
        return errors::new("crypto/rsa: missing public modulus")
    }
    if pub.n.nat().is_odd() == 0 {
        return errors::new("crypto/rsa: public modulus is even")
    }
    if pub.n.bit_len() < 2048 {
        return errors::new("crypto/rsa: public modulus too small")
    }
    if pub.n.bit_len() % 2 == 1 {
        return errors::new("crypto/rsa: public modulus bit length not even")
    }
    let mutable e = pub.e
    while e.length() > 0 and e[0] == 0 {
        e = e[1..]
    }
    if e.length() < 32 / 8 or (e.length() == 32 / 8 and e[0] < 0x80) {
        return errors::new("crypto/rsa: public exponent too small")
    }
    if e.length() > 256 / 8 {
        return errors::new("crypto/rsa: public exponent too large")
    }
    if e[e.length() - 1] & 1 == 0 {
        return errors::new("crypto/rsa: public exponent is even")
    }
    return nil
}

function encrypt_large_exponent(pub: &TestingOnlyLargeExponentPublicKey, plaintext: [byte]) -> ([byte], Error) {
    let (m, err) = bigmod::new_nat().set_bytes(plaintext, pub.n)
    if err != nil {
        return (nil, err)
    }
    return (bigmod::new_nat().exp(m, pub.e, pub.n).bytes(pub.n), nil)
}

export function testing_only_large_exponent_verify_pkcs1v15(mutable pub: &TestingOnlyLargeExponentPublicKey, hash: string, hashed: [byte], sig: [byte]) -> Error {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash_name(hash)
    {
        let err = check_large_exponent_public_key(pub)
        if err != nil {
            return err
        }
    }
    if pub.size() != sig.length() {
        return err_verification
    }
    let (em, mutable err) = encrypt_large_exponent(pub, sig)
    if err != nil {
        return err_verification
    }
    let mutable expected: [byte] = nil
    (expected, err) = pkcs1v15_construct_em(&PublicKey { n: pub.n }, hash, hashed)
    if err != nil {
        return err_verification
    }
    if not bytes::equal(em, expected) {
        return err_verification
    }
    return nil
}

export function testing_only_large_exponent_verify_pss(mutable pub: &TestingOnlyLargeExponentPublicKey, hash: hash::Hash, digest: [byte], sig: [byte]) -> Error {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    {
        let err = check_large_exponent_public_key(pub)
        if err != nil {
            return err
        }
    }
    if sig.length() != pub.size() {
        return err_verification
    }
    let em_bits = pub.n.bit_len() - 1
    let em_len = (em_bits + 7) / 8
    let (mutable em, err) = encrypt_large_exponent(pub, sig)
    if err != nil {
        return err_verification
    }
    while em.length() > em_len and em.length() > 0 {
        if em[0] != 0 {
            return err_verification
        }
        em = em[1..]
    }
    return emsa_pss_verify(digest, em, em_bits, PSS_SALT_LENGTH_AUTODETECT, hash)
}

// TestingOnlyLargeExponentPrivateKey is a variant of `PrivateKey` that supports
// large public exponents. It is only meant for supporting the full ACVP test
// suite. This type must not be used in production code.
export struct TestingOnlyLargeExponentPrivateKey {
    n: &bigmod::Modulus,
    e: [byte],
    d: &bigmod::Nat,
    p: &bigmod::Modulus,
    q: &bigmod::Modulus,
    d_p: [byte],
    d_q: [byte],
    q_inv: &bigmod::Nat,
}

export function (mutable priv: &TestingOnlyLargeExponentPrivateKey).size() -> integer {
    return (priv.n.bit_len() + 7) / 8
}

// testing_only_new_large_exponent_private_key_with_precomputation creates a new RSA private key
// with a large public exponent from the given parameters. It is only meant for ACVP testing.
export function testing_only_new_large_exponent_private_key_with_precomputation(n_1: [byte], e: [byte], d: [byte], p_1: [byte], q_1: [byte], d_p: [byte], d_q: [byte], q_inv: [byte]) -> (&TestingOnlyLargeExponentPrivateKey, Error) {
    let (n, mutable err) = bigmod::new_modulus(n_1)
    if err != nil {
        return (nil, err)
    }
    let mutable p: &bigmod::Modulus = nil
    (p, err) = bigmod::new_modulus(p_1)
    if err != nil {
        return (nil, err)
    }
    let mutable q: &bigmod::Modulus = nil
    (q, err) = bigmod::new_modulus(q_1)
    if err != nil {
        return (nil, err)
    }
    let mutable d_n: &bigmod::Nat = nil
    (d_n, err) = bigmod::new_nat().set_bytes(d, n)
    if err != nil {
        return (nil, err)
    }
    let mutable q_inv_nat: &bigmod::Nat = nil
    (q_inv_nat, err) = bigmod::new_nat().set_bytes(q_inv, p)
    if err != nil {
        return (nil, err)
    }
    let priv = &TestingOnlyLargeExponentPrivateKey { n: n, e: e, d: d_n, p: p, q: q, d_p: d_p, d_q: d_q, q_inv: q_inv_nat }
    {
        let err = check_large_exponent_private_key(priv)
        if err != nil {
            return (nil, err)
        }
    }
    return (priv, nil)
}

function check_large_exponent_private_key(priv: &TestingOnlyLargeExponentPrivateKey) -> Error {
    let pub = &TestingOnlyLargeExponentPublicKey { n: priv.n, e: priv.e }
    {
        let err = check_large_exponent_public_key(pub)
        if err != nil {
            return err
        }
    }
    let n = priv.n
    let mutable p = priv.p
    let mutable q = priv.q
    if p.bit_len() != q.bit_len() {
    }
    let mutable p_n = bigmod::new_nat().expand_for(n)
    {
        let (_, err) = p_n.set_bytes(p.nat().bytes(p), n)
        if err != nil {
            return errors::new("crypto/rsa: invalid prime")
        }
    }
    let mutable q_n = bigmod::new_nat().expand_for(n)
    {
        let (_, err) = q_n.set_bytes(q.nat().bytes(q), n)
        if err != nil {
            return errors::new("crypto/rsa: invalid prime")
        }
    }
    if p_n.mul(q_n, n).is_zero() != 1 {
        return errors::new("crypto/rsa: p * q != n")
    }
    let (p_minus1, mutable err) = bigmod::new_modulus(p.nat().sub_one(p).bytes(p))
    if err != nil {
        return errors::new("crypto/rsa: invalid prime")
    }
    let mutable d_p: &bigmod::Nat = nil
    (d_p, err) = bigmod::new_nat().set_bytes(priv.d_p, p_minus1)
    if err != nil {
        return errors::new("crypto/rsa: invalid CRT exponent")
    }
    let mutable de = bigmod::new_nat()
    {
        let (_, err) = de.set_bytes(priv.e, p_minus1)
        if err != nil {
            let (e_nat, _) = bigmod::new_nat().set_bytes(priv.e, priv.n)
            de.mod(e_nat, p_minus1)
        }
    }
    de.mul(d_p, p_minus1)
    if de.is_one() != 1 {
        return errors::new("crypto/rsa: invalid CRT exponent")
    }
    let mutable q_minus1: &bigmod::Modulus = nil
    (q_minus1, err) = bigmod::new_modulus(q.nat().sub_one(q).bytes(q))
    if err != nil {
        return errors::new("crypto/rsa: invalid prime")
    }
    let mutable d_q: &bigmod::Nat = nil
    (d_q, err) = bigmod::new_nat().set_bytes(priv.d_q, q_minus1)
    if err != nil {
        return errors::new("crypto/rsa: invalid CRT exponent")
    }
    {
        let (_, err) = de.set_bytes(priv.e, q_minus1)
        if err != nil {
            let (e_nat, _) = bigmod::new_nat().set_bytes(priv.e, priv.n)
            de.mod(e_nat, q_minus1)
        }
    }
    de.mul(d_q, q_minus1)
    if de.is_one() != 1 {
        return errors::new("crypto/rsa: invalid CRT exponent")
    }
    let mutable q_p: &bigmod::Nat = nil
    (q_p, err) = bigmod::new_nat().set_overflowing_bytes(q.nat().bytes(q), p)
    if err != nil {
        q_p = bigmod::new_nat().mod(q.nat(), p)
    }
    if q_p.mul(priv.q_inv, p).is_one() != 1 {
        return errors::new("crypto/rsa: invalid CRT coefficient")
    }
    return nil
}

function decrypt_large_exponent(priv: &TestingOnlyLargeExponentPrivateKey, ciphertext: [byte]) -> ([byte], Error) {
    let n = priv.n
    let (c, err) = bigmod::new_nat().set_bytes(ciphertext, n)
    if err != nil {
        return (nil, err_decryption)
    }
    let p = priv.p
    let mutable q = priv.q
    let mutable t0 = bigmod::new_nat()
    let mutable m = bigmod::new_nat().exp(t0.mod(c, p), priv.d_p, p)
    let mutable m2 = bigmod::new_nat().exp(t0.mod(c, q), priv.d_q, q)
    m.sub(t0.mod(m2, p), p)
    m.mul(priv.q_inv, p)
    m.expand_for(n).mul(t0.mod(q.nat(), n), n)
    m.add(m2.expand_for(n), n)
    return (m.bytes(n), nil)
}

// testing_only_large_exponent_decrypt_oaep decrypts ciphertext using RSAES-OAEP with
// a private key that has a large public exponent. It is only meant for ACVP testing.
export function testing_only_large_exponent_decrypt_oaep(hash: hash::Hash, mgf_hash: hash::Hash, mutable priv: &TestingOnlyLargeExponentPrivateKey, ciphertext: [byte], label: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    check_approved_hash(mgf_hash)
    let k = priv.size()
    if ciphertext.length() > k or k < hash.size() * 2 + 2 {
        return (nil, err_decryption)
    }
    let (em, err) = decrypt_large_exponent(priv, ciphertext)
    if err != nil {
        return (nil, err)
    }
    hash.reset()
    hash.write(label)
    let l_hash = hash.sum(nil)
    let first_byte_is_zero = constanttime::byte_eq(em[0], 0)
    let seed = em[1..<hash.size() + 1]
    let db = em[hash.size() + 1..]
    mgf1_xor(seed, mgf_hash, db)
    mgf1_xor(db, mgf_hash, seed)
    let l_hash2 = db[0..<hash.size()]
    let l_hash2_good = subtle::constant_time_compare(l_hash, l_hash2)
    let mutable looking_for_index: integer = 0
    let mutable index: integer = 0
    let mutable invalid: integer = 0
    looking_for_index = 1
    let rest = db[hash.size()..]
    {
        let mutable i = 0
        while i < rest.length() {
            let equals0 = constanttime::byte_eq(rest[i], 0)
            let equals1 = constanttime::byte_eq(rest[i], 1)
            index = constanttime::select(looking_for_index & equals1, i, index)
            looking_for_index = constanttime::select(equals1, 0, looking_for_index)
            invalid = constanttime::select(looking_for_index & ~equals0, 1, invalid)
            i += 1
        }
    }
    if first_byte_is_zero & l_hash2_good & ~invalid & ~looking_for_index != 1 {
        return (nil, err_decryption)
    }
    return (rest[index + 1..], nil)
}

// testing_only_large_exponent_encrypt_oaep encrypts the given message with RSAES-OAEP
// using a public key with a large exponent. It is only meant for ACVP testing.
export function testing_only_large_exponent_encrypt_oaep(hash: hash::Hash, mgf_hash: hash::Hash, random: io::Reader, mutable pub: &TestingOnlyLargeExponentPublicKey, msg: [byte], label: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    check_approved_hash(mgf_hash)
    {
        let err = check_large_exponent_public_key(pub)
        if err != nil {
            return (nil, err)
        }
    }
    let k = pub.size()
    if msg.length() > k - 2 * hash.size() - 2 {
        return (nil, err_message_too_long)
    }
    hash.reset()
    hash.write(label)
    let l_hash = hash.sum(nil)
    let em = ([byte])::with_length(k)
    let seed = em[1..<1 + hash.size()]
    let mutable db = em[1 + hash.size()..]
    db[0..<hash.size()].copy_from(l_hash)
    db[db.length() - msg.length() - 1] = 1
    db[db.length() - msg.length()..].copy_from(msg)
    {
        let err = drbg::read_with_reader(random, seed)
        if err != nil {
            return (nil, err)
        }
    }
    mgf1_xor(db, mgf_hash, seed)
    mgf1_xor(seed, mgf_hash, db)
    return encrypt_large_exponent(pub, em)
}
