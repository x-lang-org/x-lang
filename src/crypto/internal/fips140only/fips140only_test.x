// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140only/fips140only_test.go
module fips140only_test

import crypto
import crypto.aes
import crypto.cipher
import crypto.des
import crypto.dsa
import crypto.ecdh
import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.hkdf
import crypto.hmac
import crypto.hpke
import crypto.internal.cryptotest
import crypto.internal.fips140
import crypto.internal.fips140only
import crypto.md5
import crypto.mlkem
import crypto.mlkem.mlkemtest
import crypto.pbkdf2
import crypto.rand
import crypto.rc4
import crypto.rsa
import crypto.sha1
import crypto.sha256
import crypto.sha3 as _
import crypto.sha512 as _
import crypto.x509
import encoding.pem
import fmt
import internal.godebug
import io
import math.big
import os
import strings
import testing
import "golang.org/x/crypto/chacha20poly1305"

export function test_fips140_only(mutable t: &testing::T) {
    if not fips140only::enforced() {
        cryptotest::rerun_with_fips140_enforced(t)
        return
    }
    t.run("cryptocustomrand=0", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", os::getenv("GODEBUG") + ",cryptocustomrand=0")
        test_fips140_only_inner(t)
    })
    t.run("cryptocustomrand=1", function(mutable t: &testing::T) {
        t.setenv("GODEBUG", os::getenv("GODEBUG") + ",cryptocustomrand=1")
        test_fips140_only_inner(t)
    })
}

function test_fips140_only_inner(mutable t: &testing::T) {
    if not fips140only::enforced() {
        t.common.fatal("FIPS 140-only mode not enforced")
    }
    t.common.logf("GODEBUG=fips140=only enabled")
    fips140::reset_service_indicator()
    let (aes_block, mutable err) = aes::new_cipher(([byte])::with_length(16))
    if err != nil {
        t.common.fatal(err)
    }
    let not_aes_block = BlockWrap { block: aes_block }
    let iv = ([byte])::with_length(aes::BLOCK_SIZE)
    cipher::new_cbc_encrypter(aes_block, iv)
    expect_panic(t, function() {
        cipher::new_cbc_encrypter(not_aes_block, iv)
    })
    cipher::new_cbc_decrypter(aes_block, iv)
    expect_panic(t, function() {
        cipher::new_cbc_decrypter(not_aes_block, iv)
    })
    expect_panic(t, function() {
        cipher::new_cfb_encrypter(aes_block, iv)
    })
    expect_panic(t, function() {
        cipher::new_cfb_decrypter(aes_block, iv)
    })
    cipher::new_ctr(aes_block, iv)
    expect_panic(t, function() {
        cipher::new_ctr(not_aes_block, iv)
    })
    expect_panic(t, function() {
        cipher::new_ofb(aes_block, iv)
    })
    expect_err(t, err_ret2(cipher::new_gcm(aes_block)))
    expect_err(t, err_ret2(cipher::new_gcm_with_nonce_size(aes_block, 12)))
    expect_err(t, err_ret2(cipher::new_gcm_with_tag_size(aes_block, 12)))
    expect_no_err(t, err_ret2(cipher::new_gcm_with_random_nonce(aes_block)))
    expect_err(t, err_ret2(des::new_cipher(([byte])::with_length(8))))
    expect_err(t, err_ret2(des::new_triple_des_cipher(([byte])::with_length(24))))
    expect_err(t, err_ret2(rc4::new_cipher(([byte])::with_length(16))))
    expect_err(t, err_ret2(chacha20poly1305::new(([byte])::with_length(chacha20poly1305::KEY_SIZE))))
    expect_err(t, err_ret2(chacha20poly1305::new_x(([byte])::with_length(chacha20poly1305::KEY_SIZE))))
    expect_panic(t, function() {
        md5::new().sum(nil)
    })
    expect_err(t, err_ret2(md5::new().write(([byte])::with_length(16))))
    expect_panic(t, function() {
        md5::sum("foo" as [byte])
    })
    expect_panic(t, function() {
        sha1::new().sum(nil)
    })
    expect_err(t, err_ret2(sha1::new().write(([byte])::with_length(16))))
    expect_panic(t, function() {
        sha1::sum("foo" as [byte])
    })
    with_approved_hash(function(h: crypto::Hash) {
        h.new().sum(nil)
    })
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_panic(t, function() {
            h.new().sum(nil)
        })
    })
    expect_err(t, err_ret2(pbkdf2::key(sha256::new, "password", ([byte])::with_length(16), 1, 10)))
    expect_err(t, err_ret2(pbkdf2::key(sha256::new, "password", ([byte])::with_length(10), 1, 14)))
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_err(t, err_ret2(pbkdf2::key(h.new, "password", ([byte])::with_length(16), 1, 14)))
    })
    with_approved_hash(function(h: crypto::Hash) {
        expect_no_err(t, err_ret2(pbkdf2::key(h.new, "password", ([byte])::with_length(16), 1, 14)))
    })
    expect_panic(t, function() {
        hmac::new(sha256::new, ([byte])::with_length(10))
    })
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_panic(t, function() {
            hmac::new(h.new, ([byte])::with_length(16))
        })
    })
    with_approved_hash(function(h: crypto::Hash) {
        hmac::new(h.new, ([byte])::with_length(16))
    })
    expect_err(t, err_ret2(hkdf::key(sha256::new, ([byte])::with_length(10), nil, "", 16)))
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_err(t, err_ret2(hkdf::key(h.new, ([byte])::with_length(16), nil, "", 16)))
    })
    with_approved_hash(function(h: crypto::Hash) {
        expect_no_err(t, err_ret2(hkdf::key(h.new, ([byte])::with_length(16), nil, "", 16)))
    })
    expect_err(t, err_ret2(hkdf::extract(sha256::new, ([byte])::with_length(10), nil)))
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_err(t, err_ret2(hkdf::extract(h.new, ([byte])::with_length(16), nil)))
    })
    with_approved_hash(function(h: crypto::Hash) {
        expect_no_err(t, err_ret2(hkdf::extract(h.new, ([byte])::with_length(16), nil)))
    })
    expect_err(t, err_ret2(hkdf::expand(sha256::new, ([byte])::with_length(10), "", 16)))
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_err(t, err_ret2(hkdf::expand(h.new, ([byte])::with_length(16), "", 16)))
    })
    with_approved_hash(function(h: crypto::Hash) {
        expect_no_err(t, err_ret2(hkdf::expand(h.new, ([byte])::with_length(16), "", 16)))
    })
    expect_err(t, err_ret2(rand::prime(rand::reader, 10)))
    expect_err(t, dsa::generate_parameters(&dsa::Parameters {}, rand::reader, dsa::L1024_N160))
    expect_err(t, dsa::generate_key(&dsa::PrivateKey {}, rand::reader))
    expect_err(t, err_ret3(dsa::sign(rand::reader, &dsa::PrivateKey {}, ([byte])::with_length(16))))
    expect_panic(t, function() {
        dsa::verify(&dsa::PublicKey {}, ([byte])::with_length(16), big::new_int(1), big::new_int(1))
    })
    expect_err(t, err_ret2(ecdh::x25519().generate_key(rand::reader)))
    expect_err(t, err_ret2(ecdh::x25519().new_private_key(([byte])::with_length(32))))
    expect_err(t, err_ret2(ecdh::x25519().new_public_key(([byte])::with_length(32))))
    for curve in [ecdh::p256(), ecdh::p384(), ecdh::p521()] {
        expect_err_if_custom_rand(t, err_ret2(curve.generate_key(ReaderWrap { reader: rand::reader })))
        let (mutable k, err) = curve.generate_key(rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
        expect_no_err(t, err_ret2(curve.new_private_key(k.bytes())))
        expect_no_err(t, err_ret2(curve.new_public_key(k.public_key().bytes())))
    }
    for curve in [elliptic::p256(), elliptic::p384(), elliptic::p521()] {
        expect_err_if_custom_rand(t, err_ret2(ecdsa::generate_key(curve, ReaderWrap { reader: rand::reader })))
        let (mutable k, err) = ecdsa::generate_key(curve, rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
        expect_err_if_custom_rand(t, err_ret2(k.sign(ReaderWrap { reader: rand::reader }, ([byte])::with_length(32), nil)))
        expect_err_if_custom_rand(t, err_ret2(ecdsa::sign_asn1(ReaderWrap { reader: rand::reader }, k, ([byte])::with_length(32))))
        expect_err_if_custom_rand(t, err_ret3(ecdsa::sign(ReaderWrap { reader: rand::reader }, k, ([byte])::with_length(32))))
        expect_no_err(t, err_ret2(k.sign(rand::reader, ([byte])::with_length(32), nil)))
        expect_no_err(t, err_ret2(ecdsa::sign_asn1(rand::reader, k, ([byte])::with_length(32))))
        expect_no_err(t, err_ret3(ecdsa::sign(rand::reader, k, ([byte])::with_length(32))))
        with_non_approved_hash(function(h: crypto::Hash) {
            expect_err(t, err_ret2(k.sign(nil, ([byte])::with_length(h.size()), h)))
        })
        with_approved_hash(function(h: crypto::Hash) {
            expect_no_err(t, err_ret2(k.sign(nil, ([byte])::with_length(h.size()), h)))
        })
    }
    let custom_curve = &elliptic::CurveParams { name: "custom", p: big::new_int(1) }
    expect_err(t, err_ret2(ecdsa::generate_key(custom_curve, rand::reader)))
    let mutable ed25519_key: ed25519::PrivateKey = nil
    (_, ed25519_key, err) = ed25519::generate_key(rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    expect_no_err(t, err_ret2(ed25519_key.sign(nil, ([byte])::with_length(32), 0 as crypto::Hash)))
    expect_no_err(t, err_ret2(ed25519_key.sign(nil, ([byte])::with_length(64), crypto::SHA512)))
    expect_err(t, err_ret2(ed25519_key.sign(nil, ([byte])::with_length(32), &ed25519::Options { context: "test" })))
    expect_no_err(t, err_ret2(ed25519_key.sign(nil, ([byte])::with_length(64), &ed25519::Options { hash: crypto::SHA512, context: "test" })))
    expect_no_err(t, err_ret2(ed25519_key.sign(nil, ([byte])::with_length(64), &ed25519::Options { hash: crypto::SHA512 })))
    expect_err(t, err_ret2(rsa::generate_multi_prime_key(rand::reader, 3, 2048)))
    expect_err(t, err_ret2(rsa::generate_key(rand::reader, 1024)))
    expect_err(t, err_ret2(rsa::generate_key(rand::reader, 2049)))
    expect_err_if_custom_rand(t, err_ret2(rsa::generate_key(ReaderWrap { reader: rand::reader }, 2048)))
    let mutable rsa_key: &rsa::PrivateKey = nil
    (rsa_key, err) = rsa::generate_key(rand::reader, 2048)
    expect_no_err(t, err)
    let mutable small_key = parse_key(testing_key("-----BEGIN RSA TESTING KEY-----\nMIICXQIBAAKBgQDMrln6XoAa3Rjts+kRi5obbP86qSf/562RcuDO+yMXeTLHfi4M\n8ubyhoFY+UKBCGBLmmTO7ikbvQgdipkT3xVkU8nM3XTW4sxrnw0X5QXsl4PGlMo0\n5UufxYyQxe7bbjuwFz2XnN6Jz4orpOfO0s36/KVHj9lZRl+REpr/Jy+nJQIDAQAB\nAoGAJ9WEwGO01cWSzOwXH2mGX/EKCQ4TsUuS7XwogU/B6BcXyVhmuPFq/ecsdDbq\nePc62mvdU6JpELNsyWcIXKQtYsRgJHxNS+KJkCQIq6YeiAWRG0XL6q+qVj+HtT8a\n1Qrmul9ZBd23Y9wLF8pg/xWDQYvb8DPAb/xJ0e/KEBZcWU8CQQDXFCFCGpCfwyxY\nCq8G/3B94D9UYwk5mK6jRIH5m8LbaX9bKKetf8+If8TWVgeuiRjjN4WEQ78lPoSg\n3Fsz2qs3AkEA85/JCudNUf2FnY+T6h1c/2SWekZiZ1NS4lCh/C7iYuAN3oa8zGkf\ngjjR5e0+Z8rUAcZkTukxyLLaNqy6rs9GgwJAVR6pXvEGhcQHe7yWso1LpvWl+q7L\nStkrXIBTdEb54j4pYhl/6wFnUB1I+I7JsYCeseYaWFM7hfDtKoCrM6V6FwJBANxh\nKmfmnJcSkw/YlaEuNrYAs+6gRNvbEBsRfba2Yqu2qlUl5Ruz7IDMDXPEjLMvU2DX\nql2HrTU0NRlIXwdLESkCQQDGJ54H6WK1eE1YvtxCaLm28zmogcFlvc21pym+PpM1\nbXVL8iKLrG91IYQByUHZIn3WVAd2bfi4MfKagRt0ggd4\n-----END RSA TESTING KEY-----"))
    expect_no_err(t, err_ret2(rsa_key.sign(rand::reader, ([byte])::with_length(32), crypto::SHA256)))
    expect_err(t, err_ret2(small_key.sign(rand::reader, ([byte])::with_length(32), crypto::SHA256)))
    expect_err(t, err_ret2(rsa_key.sign(rand::reader, ([byte])::with_length(20), crypto::SHA1)))
    expect_no_err(t, err_ret2(rsa_key.sign(ReaderWrap { reader: rand::reader }, ([byte])::with_length(32), crypto::SHA256)))
    let mutable sig_pkcs1v15: [byte] = nil
    (sig_pkcs1v15, err) = rsa::sign_pkcs1v15(rand::reader, rsa_key, crypto::SHA256, ([byte])::with_length(32))
    expect_no_err(t, err)
    expect_err(t, err_ret2(rsa::sign_pkcs1v15(rand::reader, small_key, crypto::SHA256, ([byte])::with_length(32))))
    expect_err(t, err_ret2(rsa::sign_pkcs1v15(rand::reader, rsa_key, crypto::SHA1, ([byte])::with_length(20))))
    expect_no_err(t, err_ret2(rsa::sign_pkcs1v15(ReaderWrap { reader: rand::reader }, rsa_key, crypto::SHA256, ([byte])::with_length(32))))
    expect_err(t, err_ret2(rsa::sign_pkcs1v15(rand::reader, rsa_key, 0 as crypto::Hash, ([byte])::with_length(32))))
    expect_no_err(t, rsa::verify_pkcs1v15(&rsa_key.public_key, crypto::SHA256, ([byte])::with_length(32), sig_pkcs1v15))
    expect_err(t, rsa::verify_pkcs1v15(&small_key.public_key, crypto::SHA256, ([byte])::with_length(32), sig_pkcs1v15))
    expect_err(t, rsa::verify_pkcs1v15(&rsa_key.public_key, crypto::SHA1, ([byte])::with_length(20), sig_pkcs1v15))
    expect_err(t, rsa::verify_pkcs1v15(&rsa_key.public_key, 0 as crypto::Hash, ([byte])::with_length(32), sig_pkcs1v15))
    let mutable sig_pss: [byte] = nil
    (sig_pss, err) = rsa::sign_pss(rand::reader, rsa_key, crypto::SHA256, ([byte])::with_length(32), nil)
    expect_no_err(t, err)
    expect_err(t, err_ret2(rsa::sign_pss(rand::reader, small_key, crypto::SHA256, ([byte])::with_length(32), nil)))
    expect_err(t, err_ret2(rsa::sign_pss(rand::reader, rsa_key, crypto::SHA1, ([byte])::with_length(20), nil)))
    expect_err(t, err_ret2(rsa::sign_pss(ReaderWrap { reader: rand::reader }, rsa_key, crypto::SHA256, ([byte])::with_length(32), nil)))
    expect_no_err(t, rsa::verify_pss(&rsa_key.public_key, crypto::SHA256, ([byte])::with_length(32), sig_pss, nil))
    expect_err(t, rsa::verify_pss(&small_key.public_key, crypto::SHA256, ([byte])::with_length(32), sig_pss, nil))
    expect_err(t, rsa::verify_pss(&rsa_key.public_key, crypto::SHA1, ([byte])::with_length(20), sig_pss, nil))
    let oaep_msg = ([byte])::with_length(32)
    let mutable oaep_ciphertext: [byte] = nil
    (oaep_ciphertext, err) = rsa::encrypt_oaep(sha256::new(), rand::reader, &rsa_key.public_key, oaep_msg, nil)
    expect_no_err(t, err)
    expect_err(t, err_ret2(rsa::encrypt_oaep(sha256::new(), rand::reader, &small_key.public_key, oaep_msg, nil)))
    expect_err(t, err_ret2(rsa::encrypt_oaep(sha1::new(), rand::reader, &rsa_key.public_key, oaep_msg, nil)))
    expect_err(t, err_ret2(rsa::encrypt_oaep(sha256::new(), ReaderWrap { reader: rand::reader }, &rsa_key.public_key, oaep_msg, nil)))
    expect_no_err(t, err_ret2(rsa::encrypt_oaep_with_options(rand::reader, &rsa_key.public_key, oaep_msg, &rsa::OAEPOptions { hash: crypto::SHA256 })))
    with_approved_hash(function(h: crypto::Hash) {
        expect_no_err(t, err_ret2(rsa::encrypt_oaep_with_options(rand::reader, &rsa_key.public_key, oaep_msg, &rsa::OAEPOptions { hash: crypto::SHA256, mgf_hash: h })))
    })
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_err(t, err_ret2(rsa::encrypt_oaep_with_options(rand::reader, &rsa_key.public_key, oaep_msg, &rsa::OAEPOptions { hash: h })))
        expect_err(t, err_ret2(rsa::encrypt_oaep_with_options(rand::reader, &rsa_key.public_key, oaep_msg, &rsa::OAEPOptions { hash: crypto::SHA256, mgf_hash: h })))
    })
    expect_no_err(t, err_ret2(rsa::decrypt_oaep(sha256::new(), nil, rsa_key, oaep_ciphertext, nil)))
    expect_err(t, err_ret2(rsa::decrypt_oaep(sha256::new(), nil, small_key, oaep_ciphertext, nil)))
    expect_err(t, err_ret2(rsa::decrypt_oaep(sha1::new(), nil, rsa_key, oaep_ciphertext, nil)))
    expect_no_err(t, err_ret2(rsa_key.decrypt(nil, oaep_ciphertext, &rsa::OAEPOptions { hash: crypto::SHA256 })))
    with_non_approved_hash(function(h: crypto::Hash) {
        expect_err(t, err_ret2(rsa_key.decrypt(nil, oaep_ciphertext, &rsa::OAEPOptions { hash: h })))
        expect_err(t, err_ret2(rsa_key.decrypt(nil, oaep_ciphertext, &rsa::OAEPOptions { hash: crypto::SHA256, mgf_hash: h })))
    })
    let mutable k: &mlkem::DecapsulationKey768 = nil
    (k, err) = mlkem::generate_key768()
    expect_no_err(t, err)
    expect_err(t, err_ret3(mlkemtest::encapsulate768(k.encapsulation_key(), ([byte])::with_length(32))))
    let mutable k1024: &mlkem::DecapsulationKey1024 = nil
    (k1024, err) = mlkem::generate_key1024()
    expect_no_err(t, err)
    expect_err(t, err_ret3(mlkemtest::encapsulate1024(k1024.encapsulation_key(), ([byte])::with_length(32))))
    for kem in [
        hpke::dhkem(ecdh::p256()), hpke::dhkem(ecdh::p384()), hpke::dhkem(ecdh::p521()),
        hpke::mlkem768(), hpke::mlkem1024(), hpke::mlkem768_p256(), hpke::mlkem1024_p384(),
        hpke::mlkem768_x25519()
    ] {
        t.run(fmt::sprintf("HKPE KEM %04x", kem.id()), function(t: &testing::T) {
            let (k, mutable err) = kem.generate_key()
            expect_no_err(t, err)
            expect_no_err(t, err_ret2(kem.derive_key_pair(([byte])::with_length(64))))
            let mutable kb: [byte] = nil
            (kb, err) = k.bytes()
            expect_no_err(t, err)
            expect_no_err(t, err_ret2(kem.new_private_key(kb)))
            expect_no_err(t, err_ret2(kem.new_public_key(k.public_key().bytes())))
            cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
            let mutable c: [byte] = nil
            (c, err) = hpke::seal(k.public_key(), hpke::hkdfsha256(), hpke::aes128_gcm(), nil, nil)
            expect_no_err(t, err)
            (_, err) = hpke::open(k, hpke::hkdfsha256(), hpke::aes128_gcm(), nil, c)
            expect_no_err(t, err)
        })
    }
    expect_err(t, err_ret2(hpke::dhkem(ecdh::x25519()).generate_key()))
    expect_err(t, err_ret2(hpke::dhkem(ecdh::x25519()).derive_key_pair(([byte])::with_length(64))))
    expect_err(t, err_ret2(hpke::dhkem(ecdh::x25519()).new_private_key(([byte])::with_length(32))))
    expect_err(t, err_ret2(hpke::dhkem(ecdh::x25519()).new_public_key(([byte])::with_length(32))))
    let mutable hpke_k: hpke::PrivateKey = nil
    (hpke_k, err) = hpke::mlkem768().generate_key()
    expect_no_err(t, err)
    expect_err(t, err_ret2(hpke::seal(hpke_k.public_key(), hpke::hkdfsha256(), hpke::cha_cha20_poly1305(), nil, nil)))
    expect_err(t, err_ret2(hpke::open(hpke_k, hpke::hkdfsha256(), hpke::cha_cha20_poly1305(), nil, ([byte])::with_length(2000))))
    if not fips140::service_indicator() {
        t.common.errorf("service indicator not set")
    }
}

struct BlockWrap {
    export block: cipher::Block,
}

export function (self_recv: BlockWrap).block_size() -> integer {
    return self_recv.block.block_size()
}

export function (self_recv: BlockWrap).decrypt(dst: [byte], src: [byte]) {
    self_recv.block.decrypt(dst, src)
}

export function (self_recv: BlockWrap).encrypt(dst: [byte], src: [byte]) {
    self_recv.block.encrypt(dst, src)
}

struct ReaderWrap {
    export reader: io::Reader,
}

export function (self_recv: ReaderWrap).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

function with_approved_hash(f: (crypto::Hash) -> unit) {
    f(crypto::SHA224)
    f(crypto::SHA256)
    f(crypto::SHA384)
    f(crypto::SHA512)
    f(crypto::SHA3_224)
    f(crypto::SHA3_256)
    f(crypto::SHA3_384)
    f(crypto::SHA3_512)
    f(crypto::SHA512_224)
    f(crypto::SHA512_256)
}

function with_non_approved_hash(f: (crypto::Hash) -> unit) {
    f(crypto::MD5)
    f(crypto::SHA1)
}

function expect_panic(mutable t: &testing::T, f: () -> unit) {
    t.common.helper()
    defer function() {
        t.common.helper()
        {
            let err = recover()
            if err == nil {
                t.common.errorf("expected panic")
            } else {
                {
                    let (s, ok) = try_as<string>(err)
                    if not ok or not strings::contains(s, "FIPS 140-only") {
                        t.common.errorf("unexpected panic: %v", err)
                    }
                }
            }
        }
    }()
    f()
}

let mutable cryptocustomrand = godebug::new("cryptocustomrand")

function expect_err(mutable t: &testing::T, err: Error) {
    t.common.helper()
    if err == nil {
        t.common.errorf("expected error")
    } else if not strings::contains(err.error(), "FIPS 140-only") {
        t.common.errorf("unexpected error: %v", err)
    }
}

function expect_no_err(mutable t: &testing::T, err: Error) {
    t.common.helper()
    if err != nil {
        t.common.errorf("unexpected error: %v", err)
    }
}

function expect_err_if_custom_rand(mutable t: &testing::T, err: Error) {
    t.common.helper()
    if cryptocustomrand.value() == "1" {
        expect_err(t, err)
    } else {
        expect_no_err(t, err)
    }
}

function err_ret2<T>(_: T, err: Error) -> Error {
    return err
}

function err_ret3<T>(_: T, _: T, err: Error) -> Error {
    return err
}

function testing_key(s: string) -> string {
    return strings::replace_all(s, "TESTING KEY", "PRIVATE KEY")
}

function parse_key(s: string) -> &rsa::PrivateKey {
    let (p, _) = pem::decode(s as [byte])
    let (k, err) = x509::parse_pkcs1_private_key(p.bytes)
    if err != nil {
        panic(err)
    }
    return k
}
