// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/rsa/rsa.go
module rsa

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.bigmod
import errors

export struct PublicKey {
    export n: &bigmod::Modulus,
    export e: integer,
}

// PublicKey.size returns the modulus size in bytes. Raw signatures and ciphertexts
// for or by this public key will have the same size.
export function (mutable pub: &PublicKey).size() -> integer {
    return (pub.n.bit_len() + 7) / 8
}

export struct PrivateKey {
    pub: PublicKey,
    d: &bigmod::Nat,
    p: &bigmod::Modulus,
    q: &bigmod::Modulus,
    d_p: [byte],
    d_q: [byte],
    q_inv: &bigmod::Nat,
    fips_approved: boolean,
}

export function (mutable priv: &PrivateKey).public_key() -> &PublicKey {
    return &priv.pub
}

// new_private_key creates a new RSA private key from the given parameters.
// All values are in big-endian byte slice format, and may have leading zeros
// or be shorter if leading zeroes were trimmed.
export function new_private_key(n_1: [byte], e: integer, d: [byte], p_1: [byte], q_1: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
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
    return new_private_key_inner(n, e, d_n, p, q)
}

function new_private_key_inner(n: &bigmod::Modulus, e: integer, d: &bigmod::Nat, mutable p: &bigmod::Modulus, mutable q: &bigmod::Modulus) -> (&PrivateKey, Error) {
    let mutable p_minus_one = p.nat().sub_one(p)
    let (p_minus_one_mod, mutable err) = bigmod::new_modulus(p_minus_one.bytes(p))
    if err != nil {
        return (nil, err)
    }
    let d_p = bigmod::new_nat().mod(d, p_minus_one_mod).bytes(p_minus_one_mod)
    let mutable q_minus_one = q.nat().sub_one(q)
    let mutable q_minus_one_mod: &bigmod::Modulus = nil
    (q_minus_one_mod, err) = bigmod::new_modulus(q_minus_one.bytes(q))
    if err != nil {
        return (nil, err)
    }
    let d_q = bigmod::new_nat().mod(d, q_minus_one_mod).bytes(q_minus_one_mod)
    if p.nat().is_odd() == 0 {
        return (nil, errors::new("crypto/rsa: p is even"))
    }
    let p_minus_two = p.nat().sub_one(p).sub_one(p).bytes(p)
    let mutable q_inv = bigmod::new_nat().mod(q.nat(), p)
    q_inv.exp(q_inv, p_minus_two, p)
    let pk = &PrivateKey { pub: PublicKey { n: n, e: e }, d: d, p: p, q: q, d_p: d_p, d_q: d_q, q_inv: q_inv }
    {
        let err = check_private_key(pk)
        if err != nil {
            return (nil, err)
        }
    }
    return (pk, nil)
}

// new_private_key_with_precomputation creates a new RSA private key from the given
// parameters, which include precomputed CRT values.
export function new_private_key_with_precomputation(n_1: [byte], e: integer, d: [byte], p_1: [byte], q_1: [byte], d_p: [byte], d_q: [byte], q_inv: [byte]) -> (&PrivateKey, Error) {
    fips_self_test()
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
    let pk = &PrivateKey { pub: PublicKey { n: n, e: e }, d: d_n, p: p, q: q, d_p: d_p, d_q: d_q, q_inv: q_inv_nat }
    {
        let err = check_private_key(pk)
        if err != nil {
            return (nil, err)
        }
    }
    return (pk, nil)
}

// new_private_key_without_crt creates a new RSA private key from the given parameters.
// This is meant for deprecated multi-prime keys, and is not FIPS 140 compliant.
export function new_private_key_without_crt(n_1: [byte], e: integer, d: [byte]) -> (&PrivateKey, Error) {
    let (n, mutable err) = bigmod::new_modulus(n_1)
    if err != nil {
        return (nil, err)
    }
    let mutable d_n: &bigmod::Nat = nil
    (d_n, err) = bigmod::new_nat().set_bytes(d, n)
    if err != nil {
        return (nil, err)
    }
    let pk = &PrivateKey { pub: PublicKey { n: n, e: e }, d: d_n }
    {
        let err = check_private_key(pk)
        if err != nil {
            return (nil, err)
        }
    }
    return (pk, nil)
}

// PrivateKey.export returns the key parameters in big-endian byte slice format.
// P, Q, dP, dQ, and qInv may be nil if the key was created with
// NewPrivateKeyWithoutCRT.
export function (mutable priv: &PrivateKey).export() -> ([byte], integer, [byte], [byte], [byte], [byte], [byte], [byte]) {
    let mutable n: [byte] = nil
    let mutable e: integer = 0
    let mutable d: [byte] = nil
    let mutable p: [byte] = nil
    let mutable q: [byte] = nil
    let mutable d_p: [byte] = nil
    let mutable d_q: [byte] = nil
    let mutable q_inv: [byte] = nil
    n = priv.pub.n.nat().bytes(priv.pub.n)
    e = priv.pub.e
    d = priv.d.bytes(priv.pub.n)
    if priv.d_p == nil {
        return (n, e, d, p, q, d_p, d_q, q_inv)
    }
    p = priv.p.nat().bytes(priv.p)
    q = priv.q.nat().bytes(priv.q)
    d_p = bytes::clone(priv.d_p)
    d_q = bytes::clone(priv.d_q)
    q_inv = priv.q_inv.bytes(priv.p)
    return (n, e, d, p, q, d_p, d_q, q_inv)
}

// check_private_key is called by the NewPrivateKey and GenerateKey functions, and
// is allowed to modify priv.fipsApproved.
function check_private_key(mutable priv: &PrivateKey) -> Error {
    priv.fips_approved = true
    {
        let (fips_approved, err) = check_public_key(&priv.pub)
        if err != nil {
            return err
        } else if not fips_approved {
            priv.fips_approved = false
        }
    }
    if priv.d_p == nil {
        priv.fips_approved = false
        return nil
    }
    let mutable n = priv.pub.n
    let mutable p = priv.p
    let mutable q = priv.q
    if p.bit_len() != q.bit_len() {
        priv.fips_approved = false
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
    de.set_uint(priv.pub.e as uint).expand_for(p_minus1)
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
    de.set_uint(priv.pub.e as uint).expand_for(q_minus1)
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
    let mutable d_p1 = bigmod::new_nat().mod(priv.d, p_minus1)
    if d_p1.equal(d_p) != 1 {
        return errors::new("crypto/rsa: d does not match dP")
    }
    let mutable d_q1 = bigmod::new_nat().mod(priv.d, q_minus1)
    if d_q1.equal(d_q) != 1 {
        return errors::new("crypto/rsa: d does not match dQ")
    }
    let mutable diff = bigmod::new_nat()
    {
        let (q_p, err) = bigmod::new_nat().set_bytes(q.nat().bytes(q), p)
        if err != nil {
            let (p_q, err) = bigmod::new_nat().set_bytes(p.nat().bytes(p), q)
            if err != nil {
                return errors::new("crypto/rsa: p == q")
            }
            diff.expand_for(q).sub(p_q, q)
        } else {
            diff.expand_for(p).sub(q_p, p)
        }
    }
    if diff.bit_len_var_time() <= n.bit_len() / 2 - 100 {
        return errors::new("crypto/rsa: |p - q| too small")
    }
    if priv.d.bit_len_var_time() <= n.bit_len() / 2 {
        return errors::new("crypto/rsa: d too small")
    }
    return nil
}

function check_public_key(mutable pub: &PublicKey) -> (boolean, Error) {
    let mutable fips_approved: boolean = false
    fips_approved = true
    if pub.n == nil {
        return (false, errors::new("crypto/rsa: missing public modulus"))
    }
    if pub.n.nat().is_odd() == 0 {
        return (false, errors::new("crypto/rsa: public modulus is even"))
    }
    if pub.n.bit_len() < 2048 {
        fips_approved = false
    }
    if pub.n.bit_len() % 2 == 1 {
        fips_approved = false
    }
    if pub.e < 2 {
        return (false, errors::new("crypto/rsa: public exponent too small or negative"))
    }
    if pub.e & 1 == 0 {
        return (false, errors::new("crypto/rsa: public exponent is even"))
    }
    if pub.e <= 1 << 16 {
        fips_approved = false
    }
    if pub.e > (1 << 31) - 1 {
        return (false, errors::new("crypto/rsa: public exponent too large"))
    }
    return (fips_approved, nil)
}

// encrypt performs the RSA public key operation.
export function encrypt(pub: &PublicKey, plaintext: [byte]) -> ([byte], Error) {
    fips140::record_non_approved()
    {
        let (_, err) = check_public_key(pub)
        if err != nil {
            return (nil, err)
        }
    }
    return encrypt_inner(pub, plaintext)
}

function encrypt_inner(pub: &PublicKey, plaintext: [byte]) -> ([byte], Error) {
    let (m, err) = bigmod::new_nat().set_bytes(plaintext, pub.n)
    if err != nil {
        return (nil, err)
    }
    return (bigmod::new_nat().exp_short_var_time(m, pub.e as uint, pub.n).bytes(pub.n), nil)
}

export let err_message_too_long = errors::new("crypto/rsa: message too long for RSA key size")

export let err_decryption = errors::new("crypto/rsa: decryption error")

export let err_verification = errors::new("crypto/rsa: verification error")

const WITH_CHECK = true

const NO_CHECK = false

// decrypt_without_check performs the RSA private key operation.
export function decrypt_without_check(priv: &PrivateKey, ciphertext: [byte]) -> ([byte], Error) {
    fips140::record_non_approved()
    return decrypt(priv, ciphertext, NO_CHECK)
}

// decrypt_with_check performs the RSA private key operation and checks the
// result to defend against errors in the CRT computation.
export function decrypt_with_check(priv: &PrivateKey, ciphertext: [byte]) -> ([byte], Error) {
    fips140::record_non_approved()
    return decrypt(priv, ciphertext, WITH_CHECK)
}

// decrypt performs an RSA decryption of ciphertext into out. If check is true,
// m^e is calculated and compared with ciphertext, in order to defend against
// errors in the CRT computation.
function decrypt(mutable priv: &PrivateKey, ciphertext: [byte], check: boolean) -> ([byte], Error) {
    if not priv.fips_approved {
        fips140::record_non_approved()
    }
    let mutable m: &bigmod::Nat = nil
    let n = priv.pub.n
    let e = priv.pub.e
    let (c, err) = bigmod::new_nat().set_bytes(ciphertext, n)
    if err != nil {
        return (nil, err_decryption)
    }
    if priv.d_p == nil {
        fips140::record_non_approved()
        m = bigmod::new_nat().exp(c, priv.d.bytes(n), n)
    } else {
        let p = priv.p
        let mutable q = priv.q
        let mutable t0 = bigmod::new_nat()
        m = bigmod::new_nat().exp(t0.mod(c, p), priv.d_p, p)
        let mutable m2 = bigmod::new_nat().exp(t0.mod(c, q), priv.d_q, q)
        m.sub(t0.mod(m2, p), p)
        m.mul(priv.q_inv, p)
        m.expand_for(n).mul(t0.mod(q.nat(), n), n)
        m.add(m2.expand_for(n), n)
    }
    if check {
        let mutable c1 = bigmod::new_nat().exp_short_var_time(m, e as uint, n)
        if c1.equal(c) != 1 {
            return (nil, err_decryption)
        }
    }
    return (m.bytes(n), nil)
}
