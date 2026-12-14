// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/rsa/pkcs1v22.go
module rsa

import bytes
import crypto.internal.constanttime
import crypto.internal.fips140
import crypto.internal.fips140.drbg
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3
import crypto.internal.fips140.sha512
import crypto.internal.fips140.subtle
import errors
import hash
import io

// inc_counter increments a four byte, big-endian counter.
function inc_counter(mutable c: &[byte; 4]) {
    {
        c[3] += 1
        if c[3] != 0 {
            return
        }
    }
    {
        c[2] += 1
        if c[2] != 0 {
            return
        }
    }
    {
        c[1] += 1
        if c[1] != 0 {
            return
        }
    }
    c[0] += 1
}

// mgf1_xor XORs the bytes in out with a mask generated using the MGF1 function
// specified in PKCS #1 v2.1.
function mgf1_xor(mutable out: [byte], hash: hash::Hash, seed: [byte]) {
    let mutable counter: [byte; 4] = ([byte; 4])::zero()
    let mutable digest: [byte] = nil
    let mutable done = 0
    while done < out.length() {
        hash.reset()
        hash.write(seed)
        hash.write(counter[0..<4])
        digest = hash.sum(digest[..<0])
        {
            let mutable i = 0
            while i < digest.length() and done < out.length() {
                out[done] ^= digest[i]
                done += 1
                i += 1
            }
        }
        inc_counter(&counter)
    }
}

function emsa_pss_encode(m_hash: [byte], em_bits: integer, salt: [byte], hash: hash::Hash) -> ([byte], Error) {
    let h_len = hash.size()
    let s_len = salt.length()
    let em_len = (em_bits + 7) / 8
    if m_hash.length() != h_len {
        return (nil, errors::new("crypto/rsa: input must be hashed with given hash"))
    }
    if em_len < h_len + s_len + 2 {
        return (nil, err_message_too_long)
    }
    let mutable em = ([byte])::with_length(em_len)
    let ps_len = em_len - s_len - h_len - 2
    let mutable db = em[..<ps_len + 1 + s_len]
    let mutable h = em[ps_len + 1 + s_len..<em_len - 1]
    let prefix: [byte; 8] = ([byte; 8])::zero()
    hash.reset()
    hash.write(prefix[..])
    hash.write(m_hash)
    hash.write(salt)
    h = hash.sum(h[..<0])
    db[ps_len] = 0x01
    db[ps_len + 1..].copy_from(salt)
    mgf1_xor(db, hash, h)
    db[0] &= 0xff >> (8 * em_len - em_bits)
    em[em_len - 1] = 0xbc
    return (em, nil)
}

const PSS_SALT_LENGTH_AUTODETECT = -1

function emsa_pss_verify(m_hash: [byte], em: [byte], em_bits: integer, mutable s_len: integer, hash: hash::Hash) -> Error {
    let h_len = hash.size()
    let em_len = (em_bits + 7) / 8
    if em_len != em.length() {
        return errors::new("rsa: internal error: inconsistent length")
    }
    if h_len != m_hash.length() {
        return err_verification
    }
    if em_len < h_len + s_len + 2 {
        return err_verification
    }
    if em[em_len - 1] != 0xbc {
        return err_verification
    }
    let mutable db = em[..<em_len - h_len - 1]
    let h = em[em_len - h_len - 1..<em_len - 1]
    let bit_mask: byte = 0xff >> (8 * em_len - em_bits)
    if em[0] & ~bit_mask != 0 {
        return err_verification
    }
    mgf1_xor(db, hash, h)
    db[0] &= bit_mask
    if s_len == PSS_SALT_LENGTH_AUTODETECT {
        let ps_len = bytes::index_byte(db, 0x01)
        if ps_len < 0 {
            return err_verification
        }
        s_len = db.length() - ps_len - 1
    }
    if s_len > h_len {
        fips140::record_non_approved()
    }
    let ps_len = em_len - h_len - s_len - 2
    for e in db[..<ps_len] {
        if e != 0x00 {
            return err_verification
        }
    }
    if db[ps_len] != 0x01 {
        return err_verification
    }
    let salt = db[db.length() - s_len..]
    hash.reset()
    let prefix: [byte; 8] = ([byte; 8])::zero()
    hash.write(prefix[..])
    hash.write(m_hash)
    hash.write(salt)
    let h0 = hash.sum(nil)
    if not bytes::equal(h0, h) {
        return err_verification
    }
    return nil
}

// pss_max_salt_length returns the maximum salt length for a given public key and
// hash function.
export function pss_max_salt_length(mutable pub: &PublicKey, hash: hash::Hash) -> (integer, Error) {
    let salt_length = (pub.n.bit_len() - 1 + 7) / 8 - 2 - hash.size()
    if salt_length < 0 {
        return (0, err_message_too_long)
    }
    if fips140::enabled and salt_length > hash.size() {
        return (hash.size(), nil)
    }
    return (salt_length, nil)
}

// sign_pss calculates the signature of hashed using RSASSA-PSS.
export function sign_pss(rand: io::Reader, mutable priv: &PrivateKey, hash: hash::Hash, hashed: [byte], salt_length: integer) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    if salt_length < 0 {
        return (nil, errors::new("crypto/rsa: salt length cannot be negative"))
    }
    if salt_length > hash.size() {
        fips140::record_non_approved()
    }
    let salt = ([byte])::with_length(salt_length)
    {
        let err = drbg::read_with_reader(rand, salt)
        if err != nil {
            return (nil, err)
        }
    }
    let em_bits = priv.pub.n.bit_len() - 1
    let (mutable em, err) = emsa_pss_encode(hashed, em_bits, salt, hash)
    if err != nil {
        return (nil, err)
    }
    {
        let em_len = em.length()
        let k = priv.pub.size()
        if em_len < k {
            let em_new = ([byte])::with_length(k)
            em_new[k - em_len..].copy_from(em)
            em = em_new
        }
    }
    return decrypt(priv, em, WITH_CHECK)
}

// verify_pss verifies sig with RSASSA-PSS automatically detecting the salt length.
export function verify_pss(pub: &PublicKey, hash: hash::Hash, digest: [byte], sig: [byte]) -> Error {
    return verify_pss_inner(pub, hash, digest, sig, PSS_SALT_LENGTH_AUTODETECT)
}

// verify_pss_with_salt_length verifies sig with RSASSA-PSS and an expected salt length.
export function verify_pss_with_salt_length(pub: &PublicKey, hash: hash::Hash, digest: [byte], sig: [byte], salt_length: integer) -> Error {
    if salt_length < 0 {
        return errors::new("crypto/rsa: salt length cannot be negative")
    }
    return verify_pss_inner(pub, hash, digest, sig, salt_length)
}

function verify_pss_inner(mutable pub: &PublicKey, hash: hash::Hash, digest: [byte], sig: [byte], salt_length: integer) -> Error {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    {
        let (fips_approved, err) = check_public_key(pub)
        if err != nil {
            return err
        } else if not fips_approved {
            fips140::record_non_approved()
        }
    }
    if sig.length() != pub.size() {
        return err_verification
    }
    let em_bits = pub.n.bit_len() - 1
    let em_len = (em_bits + 7) / 8
    let (mutable em, err) = encrypt_inner(pub, sig)
    if err != nil {
        return err_verification
    }
    while em.length() > em_len and em.length() > 0 {
        if em[0] != 0 {
            return err_verification
        }
        em = em[1..]
    }
    return emsa_pss_verify(digest, em, em_bits, salt_length, hash)
}

function check_approved_hash(hash: hash::Hash) {
    when hash is {
        &sha256::Digest | &sha512::Digest | &sha3::Digest => {
        }
        _ => {
            fips140::record_non_approved()
        }
    }
}

// encrypt_oaep encrypts the given message with RSAES-OAEP.
export function encrypt_oaep(hash: hash::Hash, mgf_hash: hash::Hash, random: io::Reader, mutable pub: &PublicKey, msg: [byte], label: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    check_approved_hash(mgf_hash)
    {
        let (fips_approved, err) = check_public_key(pub)
        if err != nil {
            return (nil, err)
        } else if not fips_approved {
            fips140::record_non_approved()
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
    return encrypt_inner(pub, em)
}

// decrypt_oaep decrypts ciphertext using RSAES-OAEP.
export function decrypt_oaep(hash: hash::Hash, mgf_hash: hash::Hash, mutable priv: &PrivateKey, ciphertext: [byte], label: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash(hash)
    check_approved_hash(mgf_hash)
    let k = priv.pub.size()
    if ciphertext.length() > k or k < hash.size() * 2 + 2 {
        return (nil, err_decryption)
    }
    let (em, err) = decrypt(priv, ciphertext, NO_CHECK)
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
