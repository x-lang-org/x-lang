// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/rsa.go
module boring

import "C" as c
import crypto
import crypto.subtle
import errors
import hash
import runtime
import strconv
import unsafe

export function generate_key_rsa(bits: integer) -> (BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, Error) {
    let bad = function(e: Error) -> (BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, BigInt, Error) {
        return (nil, nil, nil, nil, nil, nil, nil, nil, e)
    }
    let key = c::goboringcrypto_rsa_new()
    if key == nil {
        return bad(fail("RSA_new"))
    }
    defer c::goboringcrypto_rsa_free(key)
    if c::goboringcrypto_rsa_generate_key_fips(key, c::int_val(bits), nil) == 0 {
        return bad(fail("RSA_generate_key_fips"))
    }
    let mutable n: &c::GO_BIGNUM = any::zero()
    let mutable e: &c::GO_BIGNUM = any::zero()
    let mutable d: &c::GO_BIGNUM = any::zero()
    let mutable p: &c::GO_BIGNUM = any::zero()
    let mutable q: &c::GO_BIGNUM = any::zero()
    let mutable dp: &c::GO_BIGNUM = any::zero()
    let mutable dq: &c::GO_BIGNUM = any::zero()
    let mutable qinv: &c::GO_BIGNUM = any::zero()
    c::goboringcrypto_rsa_get0_key(key, &n, &e, &d)
    c::goboringcrypto_rsa_get0_factors(key, &p, &q)
    c::goboringcrypto_rsa_get0_crt_params(key, &dp, &dq, &qinv)
    return (bn_to_big(n), bn_to_big(e), bn_to_big(d), bn_to_big(p), bn_to_big(q), bn_to_big(dp), bn_to_big(dq), bn_to_big(qinv), nil)
}

export struct PublicKeyRSA {
    key: &c::GO_RSA,
}

export function new_public_key_rsa(n: BigInt, e: BigInt) -> (&PublicKeyRSA, Error) {
    let mutable key = c::goboringcrypto_rsa_new()
    if key == nil {
        return (nil, fail("RSA_new"))
    }
    if not big_to_bn(&key.n, n) or not big_to_bn(&key.e, e) {
        return (nil, fail("BN_bin2bn"))
    }
    let k = &PublicKeyRSA { key: key }
    runtime::set_finalizer(k, (&PublicKeyRSA)::finalize)
    return (k, nil)
}

function (k: &PublicKeyRSA).finalize() {
    c::goboringcrypto_rsa_free(k.key)
}

function (k: &PublicKeyRSA).with_key(f: (&c::GO_RSA) -> c::Int) -> c::Int {
    defer runtime::keep_alive(k)
    return f(k.key)
}

export struct PrivateKeyRSA {
    key: &c::GO_RSA,
}

export function new_private_key_rsa(n: BigInt, e: BigInt, d: BigInt, p: BigInt, q: BigInt, dp: BigInt, dq: BigInt, qinv: BigInt) -> (&PrivateKeyRSA, Error) {
    let mutable key = c::goboringcrypto_rsa_new()
    if key == nil {
        return (nil, fail("RSA_new"))
    }
    if not big_to_bn(&key.n, n) or not big_to_bn(&key.e, e) or not big_to_bn(&key.d, d) or not big_to_bn(&key.p, p) or not big_to_bn(&key.q, q) or not big_to_bn(&key.dmp1, dp) or not big_to_bn(&key.dmq1, dq) or not big_to_bn(&key.iqmp, qinv) {
        return (nil, fail("BN_bin2bn"))
    }
    let k = &PrivateKeyRSA { key: key }
    runtime::set_finalizer(k, (&PrivateKeyRSA)::finalize)
    return (k, nil)
}

function (k: &PrivateKeyRSA).finalize() {
    c::goboringcrypto_rsa_free(k.key)
}

function (k: &PrivateKeyRSA).with_key(f: (&c::GO_RSA) -> c::Int) -> c::Int {
    defer runtime::keep_alive(k)
    return f(k.key)
}

function setup_rsa(with_key: ((&c::GO_RSA) -> c::Int) -> c::Int, padding: c::Int, h: hash::Hash, mgf_hash: hash::Hash, label: [byte], salt_len: integer, ch: crypto::Hash, init: (&c::GO_EVP_PKEY_CTX) -> c::Int) -> (&c::GO_EVP_PKEY, &c::GO_EVP_PKEY_CTX, Error) {
    let mutable pkey: &c::GO_EVP_PKEY = any::zero()
    let mutable ctx: &c::GO_EVP_PKEY_CTX = any::zero()
    let err: Error = nil
    defer function() {
        if err != nil {
            if pkey != nil {
                c::goboringcrypto_evp_pkey_free(pkey)
                pkey = nil
            }
            if ctx != nil {
                c::goboringcrypto_evp_pkey_ctx_free(ctx)
                ctx = nil
            }
        }
    }()
    pkey = c::goboringcrypto_evp_pkey_new()
    if pkey == nil {
        return (pkey, ctx, fail("EVP_PKEY_new"))
    }
    if with_key(function(key: &c::GO_RSA) -> c::Int {
        return c::goboringcrypto_evp_pkey_set1_rsa(pkey, key)
    }) == 0 {
        return (pkey, ctx, fail("EVP_PKEY_set1_RSA"))
    }
    ctx = c::goboringcrypto_evp_pkey_ctx_new(pkey, nil)
    if ctx == nil {
        return (pkey, ctx, fail("EVP_PKEY_CTX_new"))
    }
    if init(ctx) == 0 {
        return (pkey, ctx, fail("EVP_PKEY_operation_init"))
    }
    if c::goboringcrypto_evp_pkey_ctx_set_rsa_padding(ctx, padding) == 0 {
        return (pkey, ctx, fail("EVP_PKEY_CTX_set_rsa_padding"))
    }
    if padding == c::go_rsa_pkcs1_oaep_padding {
        let md = hash_to_md(h)
        if md == nil {
            return (pkey, ctx, errors::new("crypto/rsa: unsupported hash function"))
        }
        let mgf_md = hash_to_md(mgf_hash)
        if mgf_md == nil {
            return (pkey, ctx, errors::new("crypto/rsa: unsupported hash function"))
        }
        if c::goboringcrypto_evp_pkey_ctx_set_rsa_oaep_md(ctx, md) == 0 {
            return (pkey, ctx, fail("EVP_PKEY_set_rsa_oaep_md"))
        }
        if c::goboringcrypto_evp_pkey_ctx_set_rsa_mgf1_md(ctx, mgf_md) == 0 {
            return (pkey, ctx, fail("EVP_PKEY_set_rsa_mgf1_md"))
        }
        let clabel = (*c::uint8_t)(c::goboringcrypto_openssl_malloc(c::size_t(label.length())))
        if clabel == nil {
            return (pkey, ctx, fail("OPENSSL_malloc"))
        }
        (clabel as unsafe::Pointer as &[byte; 1 << 30])[..<label.length()].copy_from(label)
        if c::goboringcrypto_evp_pkey_ctx_set0_rsa_oaep_label(ctx, clabel, c::size_t(label.length())) == 0 {
            return (pkey, ctx, fail("EVP_PKEY_CTX_set0_rsa_oaep_label"))
        }
    }
    if padding == c::go_rsa_pkcs1_pss_padding {
        if salt_len != 0 {
            if c::goboringcrypto_evp_pkey_ctx_set_rsa_pss_saltlen(ctx, c::int_val(salt_len)) == 0 {
                return (pkey, ctx, fail("EVP_PKEY_set_rsa_pss_saltlen"))
            }
        }
        let md = crypto_hash_to_md(ch)
        if md == nil {
            return (pkey, ctx, errors::new("crypto/rsa: unsupported hash function"))
        }
        if c::goboringcrypto_evp_pkey_ctx_set_rsa_mgf1_md(ctx, md) == 0 {
            return (pkey, ctx, fail("EVP_PKEY_set_rsa_mgf1_md"))
        }
    }
    return (pkey, ctx, nil)
}

function crypt_rsa(with_key: ((&c::GO_RSA) -> c::Int) -> c::Int, padding: c::Int, h: hash::Hash, mgf_hash: hash::Hash, label: [byte], salt_len: integer, ch: crypto::Hash, init: (&c::GO_EVP_PKEY_CTX) -> c::Int, crypt: (&c::GO_EVP_PKEY_CTX, &c::Uint8_t, &c::Size_t, &c::Uint8_t, c::Size_t) -> c::Int, in: [byte]) -> ([byte], Error) {
    let (pkey, ctx, err) = setup_rsa(with_key, padding, h, mgf_hash, label, salt_len, ch, init)
    if err != nil {
        return (nil, err)
    }
    defer c::goboringcrypto_evp_pkey_free(pkey)
    defer c::goboringcrypto_evp_pkey_ctx_free(ctx)
    let mutable out_len: c::Size_t = any::zero()
    if crypt(ctx, nil, &out_len, base(in), c::size_t(in.length())) == 0 {
        return (nil, fail("EVP_PKEY_decrypt/encrypt"))
    }
    let out = ([byte])::with_length(out_len)
    if crypt(ctx, base(out), &out_len, base(in), c::size_t(in.length())) == 0 {
        return (nil, fail("EVP_PKEY_decrypt/encrypt"))
    }
    return (out[..<out_len], nil)
}

export function decrypt_rsaoaep(h: hash::Hash, mgf_hash: hash::Hash, priv: &PrivateKeyRSA, ciphertext: [byte], label: [byte]) -> ([byte], Error) {
    return crypt_rsa(priv.with_key, c::go_rsa_pkcs1_oaep_padding, h, mgf_hash, label, 0, 0, decrypt_init, decrypt, ciphertext)
}

export function encrypt_rsaoaep(h: hash::Hash, mgf_hash: hash::Hash, pub: &PublicKeyRSA, msg: [byte], label: [byte]) -> ([byte], Error) {
    return crypt_rsa(pub.with_key, c::go_rsa_pkcs1_oaep_padding, h, mgf_hash, label, 0, 0, encrypt_init, encrypt, msg)
}

export function decrypt_rsapkcs1(priv: &PrivateKeyRSA, ciphertext: [byte]) -> ([byte], Error) {
    return crypt_rsa(priv.with_key, c::go_rsa_pkcs1_padding, nil, nil, nil, 0, 0, decrypt_init, decrypt, ciphertext)
}

export function encrypt_rsapkcs1(pub: &PublicKeyRSA, msg: [byte]) -> ([byte], Error) {
    return crypt_rsa(pub.with_key, c::go_rsa_pkcs1_padding, nil, nil, nil, 0, 0, encrypt_init, encrypt, msg)
}

export function decrypt_rsa_no_padding(priv: &PrivateKeyRSA, ciphertext: [byte]) -> ([byte], Error) {
    return crypt_rsa(priv.with_key, c::go_rsa_no_padding, nil, nil, nil, 0, 0, decrypt_init, decrypt, ciphertext)
}

export function encrypt_rsa_no_padding(pub: &PublicKeyRSA, msg: [byte]) -> ([byte], Error) {
    return crypt_rsa(pub.with_key, c::go_rsa_no_padding, nil, nil, nil, 0, 0, encrypt_init, encrypt, msg)
}

function decrypt_init(ctx: &c::GO_EVP_PKEY_CTX) -> c::Int {
    return c::goboringcrypto_evp_pkey_decrypt_init(ctx)
}

function decrypt(ctx: &c::GO_EVP_PKEY_CTX, out: &c::Uint8_t, out_len: &c::Size_t, in: &c::Uint8_t, in_len: c::Size_t) -> c::Int {
    return c::goboringcrypto_evp_pkey_decrypt(ctx, out, out_len, in, in_len)
}

function encrypt_init(ctx: &c::GO_EVP_PKEY_CTX) -> c::Int {
    return c::goboringcrypto_evp_pkey_encrypt_init(ctx)
}

function encrypt(ctx: &c::GO_EVP_PKEY_CTX, out: &c::Uint8_t, out_len: &c::Size_t, in: &c::Uint8_t, in_len: c::Size_t) -> c::Int {
    return c::goboringcrypto_evp_pkey_encrypt(ctx, out, out_len, in, in_len)
}

let invalid_salt_len_err = errors::new("crypto/rsa: invalid PSS salt length")

export function sign_rsapss(mutable priv: &PrivateKeyRSA, h: crypto::Hash, hashed: [byte], mutable salt_len: integer) -> ([byte], Error) {
    let md = crypto_hash_to_md(h)
    if md == nil {
        return (nil, errors::new("crypto/rsa: unsupported hash function"))
    }
    if salt_len <= -2 {
        return (nil, invalid_salt_len_err)
    }
    if salt_len == 0 {
        salt_len = -2
    }
    let mutable out: [byte] = nil
    let mutable out_len: c::Size_t = any::zero()
    if priv.with_key(function(key: &c::GO_RSA) -> c::Int {
        out = ([byte])::with_length(c::goboringcrypto_rsa_size(key))
        return c::goboringcrypto_rsa_sign_pss_mgf1(key, &out_len, base(out), c::size_t(out.length()), base(hashed), c::size_t(hashed.length()), md, nil, c::int_val(salt_len))
    }) == 0 {
        return (nil, fail("RSA_sign_pss_mgf1"))
    }
    return (out[..<out_len], nil)
}

export function verify_rsapss(mutable pub: &PublicKeyRSA, h: crypto::Hash, hashed: [byte], sig: [byte], mutable salt_len: integer) -> Error {
    let md = crypto_hash_to_md(h)
    if md == nil {
        return errors::new("crypto/rsa: unsupported hash function")
    }
    if salt_len <= -2 {
        return invalid_salt_len_err
    }
    if salt_len == 0 {
        salt_len = -2
    }
    if pub.with_key(function(key: &c::GO_RSA) -> c::Int {
        return c::goboringcrypto_rsa_verify_pss_mgf1(key, base(hashed), c::size_t(hashed.length()), md, nil, c::int_val(salt_len), base(sig), c::size_t(sig.length()))
    }) == 0 {
        return fail("RSA_verify_pss_mgf1")
    }
    return nil
}

export function sign_rsapkcs1v15(mutable priv: &PrivateKeyRSA, h: crypto::Hash, hashed: [byte]) -> ([byte], Error) {
    if h == 0 {
        let mutable out: [byte] = nil
        let mutable out_len: c::Size_t = any::zero()
        if priv.with_key(function(key: &c::GO_RSA) -> c::Int {
            out = ([byte])::with_length(c::goboringcrypto_rsa_size(key))
            return c::goboringcrypto_rsa_sign_raw(key, &out_len, base(out), c::size_t(out.length()), base(hashed), c::size_t(hashed.length()), c::go_rsa_pkcs1_padding)
        }) == 0 {
            return (nil, fail("RSA_sign_raw"))
        }
        return (out[..<out_len], nil)
    }
    let md = crypto_hash_to_md(h)
    if md == nil {
        return (nil, errors::new("crypto/rsa: unsupported hash function: " + strconv::itoa(h as integer)))
    }
    let nid = c::goboringcrypto_evp_md_type(md)
    let mutable out: [byte] = nil
    let mutable out_len: c::Uint = any::zero()
    if priv.with_key(function(key: &c::GO_RSA) -> c::Int {
        out = ([byte])::with_length(c::goboringcrypto_rsa_size(key))
        return c::goboringcrypto_rsa_sign(nid, base(hashed), c::uint_val(hashed.length()), base(out), &out_len, key)
    }) == 0 {
        return (nil, fail("RSA_sign"))
    }
    return (out[..<out_len], nil)
}

export function verify_rsapkcs1v15(mutable pub: &PublicKeyRSA, h: crypto::Hash, hashed: [byte], sig: [byte]) -> Error {
    if h == 0 {
        let mutable out: [byte] = nil
        let mutable out_len: c::Size_t = any::zero()
        if pub.with_key(function(key: &c::GO_RSA) -> c::Int {
            out = ([byte])::with_length(c::goboringcrypto_rsa_size(key))
            return c::goboringcrypto_rsa_verify_raw(key, &out_len, base(out), c::size_t(out.length()), base(sig), c::size_t(sig.length()), c::go_rsa_pkcs1_padding)
        }) == 0 {
            return fail("RSA_verify")
        }
        if subtle::constant_time_compare(hashed, out[..<out_len]) != 1 {
            return fail("RSA_verify")
        }
        return nil
    }
    let md = crypto_hash_to_md(h)
    if md == nil {
        return errors::new("crypto/rsa: unsupported hash function")
    }
    let nid = c::goboringcrypto_evp_md_type(md)
    if pub.with_key(function(key: &c::GO_RSA) -> c::Int {
        return c::goboringcrypto_rsa_verify(nid, base(hashed), c::size_t(hashed.length()), base(sig), c::size_t(sig.length()), key)
    }) == 0 {
        return fail("RSA_verify")
    }
    return nil
}
