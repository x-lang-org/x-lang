// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/rsa_wycheproof_test.go
module rsa_test

import bytes
import crypto.internal.cryptotest.wycheproof
import crypto.rsa
import crypto.x509
import fmt
import slices
import testing

export function test_rsaoaep_decrypt_wycheproof(mutable t: &testing::T) {
    let flags_should_pass = { "Constructed": true, "EncryptionWithLabel": true, "SmallIntegerCiphertext": true }
    for file in [
        "rsa_oaep_2048_sha1_mgf1sha1_test.json", "rsa_oaep_2048_sha224_mgf1sha1_test.json",
        "rsa_oaep_2048_sha224_mgf1sha224_test.json", "rsa_oaep_2048_sha256_mgf1sha1_test.json",
        "rsa_oaep_2048_sha256_mgf1sha256_test.json", "rsa_oaep_2048_sha384_mgf1sha1_test.json",
        "rsa_oaep_2048_sha384_mgf1sha384_test.json", "rsa_oaep_2048_sha512_224_mgf1sha1_test.json",
        "rsa_oaep_2048_sha512_224_mgf1sha512_224_test.json",
        "rsa_oaep_2048_sha512_mgf1sha1_test.json", "rsa_oaep_2048_sha512_mgf1sha512_test.json",
        "rsa_oaep_3072_sha256_mgf1sha1_test.json", "rsa_oaep_3072_sha256_mgf1sha256_test.json",
        "rsa_oaep_3072_sha512_256_mgf1sha1_test.json",
        "rsa_oaep_3072_sha512_256_mgf1sha512_256_test.json",
        "rsa_oaep_3072_sha512_mgf1sha1_test.json", "rsa_oaep_3072_sha512_mgf1sha512_test.json",
        "rsa_oaep_4096_sha256_mgf1sha1_test.json", "rsa_oaep_4096_sha256_mgf1sha256_test.json",
        "rsa_oaep_4096_sha512_mgf1sha1_test.json", "rsa_oaep_4096_sha512_mgf1sha512_test.json",
        "rsa_oaep_misc_test.json"
    ] {
        let mutable testdata = wycheproof::RsaesOaepDecryptSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            let (raw_priv, err) = x509::parse_pkcs8_private_key(wycheproof::must_decode_hex(tg.private_key_pkcs8))
            if err != nil {
                t.common.fatalf("%s failed to parse PKCS #8 private key: %s", file, err)
            }
            let mutable priv = assert_as<&rsa::PrivateKey>(raw_priv)
            let hash = wycheproof::parse_hash(tg.sha)
            let mgf_hash = wycheproof::parse_hash(tg.mgf_sha)
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let ct = wycheproof::must_decode_hex(tv.ct)
                    let label = wycheproof::must_decode_hex(tv.label)
                    let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, flags_should_pass)
                    let opts = &rsa::OAEPOptions { hash: hash, mgf_hash: mgf_hash, label: label }
                    let (plaintext, err) = priv.decrypt(nil, ct, opts)
                    if want_pass {
                        if err != nil {
                            t.common.fatalf("expected success: %s", err)
                        }
                        if not bytes::equal(plaintext, wycheproof::must_decode_hex(tv.msg)) {
                            t.common.errorf("unexpected plaintext: got %x, want %s", plaintext, tv.msg)
                        }
                    } else if err == nil {
                        t.common.errorf("expected failure")
                    }
                })
            }
        }
    }
}

export function test_rsapkcs1_decrypt_wycheproof(mutable t: &testing::T) {
    for file in ["rsa_pkcs1_2048_test.json", "rsa_pkcs1_3072_test.json", "rsa_pkcs1_4096_test.json"] {
        let mutable testdata = wycheproof::RsaesPkcs1DecryptSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            let (raw_priv, err) = x509::parse_pkcs8_private_key(wycheproof::must_decode_hex(tg.private_key_pkcs8))
            if err != nil {
                t.common.fatalf("%s: failed to parse PKCS #8 private key: %v", file, err)
            }
            let priv = assert_as<&rsa::PrivateKey>(raw_priv)
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let ct = wycheproof::must_decode_hex(tv.ct)
                    let expected_msg = wycheproof::must_decode_hex(tv.msg)
                    let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (plaintext, err) = rsa::decrypt_pkcs1v15(nil, priv, ct)
                    if err != nil {
                        if want_pass {
                            t.common.fatalf("DecryptPKCS1v15: %v", err)
                        }
                        return
                    }
                    if not want_pass {
                        t.common.errorf("DecryptPKCS1v15 unexpectedly succeeded")
                        return
                    }
                    if not bytes::equal(plaintext, expected_msg) {
                        t.common.errorf("plaintext mismatch: got %x, want %x", plaintext, expected_msg)
                    }
                })
            }
        }
    }
}

export function test_rsapkcs1_signatures_wycheproof(mutable t: &testing::T) {
    let mods_and_hashes = {
        2048: [
            "sha224", "sha256", "sha384", "sha512", "sha512_224", "sha512_256", "sha3_224", "sha3_256",
            "sha3_384", "sha3_512"
        ],
        3072: ["sha256", "sha384", "sha512", "sha512_256", "sha3_256", "sha3_384", "sha3_512"],
        4096: ["sha256", "sha384", "sha512", "sha512_256"],
        8192: ["sha256", "sha384", "sha512"],
    }
    let mutable files: [string] = nil
    for (m, hashes) in mods_and_hashes {
        for h in hashes {
            files = files.appending(fmt::sprintf("rsa_signature_%d_%s_test.json", m, h))
        }
    }
    let flags_should_pass = { "MissingNull": false }
    for file in files {
        let mutable testdata = wycheproof::RsassaPkcs1VerifySchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            let hash = wycheproof::parse_hash(tg.sha)
            let (pub, err) = x509::parse_pkcs1_public_key(wycheproof::must_decode_hex(tg.public_key_asn))
            if err != nil {
                t.common.fatalf("failed to decode pubkey: %v", err)
            }
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let sig = wycheproof::must_decode_hex(tv.sig)
                    let h = hash.new()
                    h.write(wycheproof::must_decode_hex(tv.msg))
                    let err = rsa::verify_pkcs1v15(pub, hash, h.sum(nil), sig)
                    let want = wycheproof::should_pass(t, tv.result, tv.flags, flags_should_pass)
                    if (err == nil) != want {
                        t.common.errorf("wanted success: %t err: %v", want, err)
                    }
                })
            }
        }
    }
}

export function test_rsapss_signatures_wycheproof(mutable t: &testing::T) {
    let files_override_to_pass_zero_s_len = {
        "rsa_pss_2048_sha1_mgf1_20_test.json": [46, 47, 48, 49, 50, 51],
        "rsa_pss_2048_sha256_mgf1_0_test.json": [67, 68, 69, 70],
        "rsa_pss_2048_sha256_mgf1_32_test.json": [67, 68, 69, 70, 71, 72],
        "rsa_pss_3072_sha256_mgf1_32_test.json": [67, 68, 69, 70, 71, 72],
        "rsa_pss_4096_sha256_mgf1_32_test.json": [67, 68, 69, 70, 71, 72],
        "rsa_pss_4096_sha512_mgf1_32_test.json": [136, 137, 138, 139, 140, 141],
        "rsa_pss_misc_test.json": nil,
    }
    for (file, override_i_ds) in files_override_to_pass_zero_s_len {
        let mutable testdata = wycheproof::RsassaPssVerifySchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            if file == "rsa_pss_misc_test.json" and tg.sha != tg.mgf_sha {
                continue
            }
            let hash = wycheproof::parse_hash(tg.sha)
            let (pub, mutable err) = x509::parse_pkcs1_public_key(wycheproof::must_decode_hex(tg.public_key_asn))
            if err != nil {
                t.common.fatalf("failed to decode pubkey: %v", err)
            }
            {
                let mutable i = 0
                while i < 2 {
                    let mutable salt_label = "autoSalt"
                    if i == 1 {
                        salt_label = "vecSalt"
                    }
                    let mutable opts = &rsa::PSSOptions { hash: hash, salt_length: rsa::PSS_SALT_LENGTH_AUTO }
                    for tv in tg.tests {
                        t.run(wycheproof::test_name(file, tv) + " " + salt_label, function(mutable t: &testing::T) {
                            let h = hash.new()
                            h.write(wycheproof::must_decode_hex(tv.msg))
                            let sig = wycheproof::must_decode_hex(tv.sig)
                            err = rsa::verify_pss(pub, hash, h.sum(nil), sig, opts)
                            let mutable want = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                            if opts.salt_length == 0 and slices::contains(override_i_ds, tv.tc_id) {
                                want = true
                            }
                            if (err == nil) != want {
                                t.common.errorf("wanted success: %t err: %v", want, err)
                            }
                        })
                    }
                    opts.salt_length = tg.s_len
                    i += 1
                }
            }
        }
    }
}
