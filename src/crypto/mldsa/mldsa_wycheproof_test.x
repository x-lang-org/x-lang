// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/mldsa/mldsa_wycheproof_test.go
module mldsa_test

import bytes
import crypto
import crypto.internal.cryptotest.wycheproof
import crypto.internal.fips140.mldsa as internalmldsa
import crypto.mldsa
import slices
import testing

// test_verify_wycheproof test signature verification using the public
// mldsa API.
export function test_verify_wycheproof(mutable t: &testing::T) {
    for file in ["mldsa_44_verify_test.json", "mldsa_65_verify_test.json", "mldsa_87_verify_test.json"] {
        let mutable testdata = wycheproof::MldsaVerifySchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        let params = params_for_alg(testdata.algorithm)
        for tg in testdata.test_groups {
            let public_key = wycheproof::must_decode_hex(tg.public_key)
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (mutable pub, mutable err) = mldsa::new_public_key(params, public_key)
                    if err != nil {
                        if should_pass {
                            t.common.fatalf("NewPublicKey: %v", err)
                        }
                        return
                    }
                    if not bytes::equal(pub.bytes(), public_key) {
                        t.common.errorf("public key roundtrip mismatch")
                    }
                    let msg = wycheproof::must_decode_hex(tv.msg)
                    let sig = wycheproof::must_decode_hex(tv.sig)
                    let mutable opts = &mldsa::Options {}
                    if tv.ctx != nil {
                        opts.context = wycheproof::must_decode_hex(*tv.ctx) as string
                    }
                    err = mldsa::verify(pub, msg, sig, opts)
                    if should_pass and err != nil {
                        t.common.errorf("Verify: %v", err)
                    }
                    if not should_pass and err == nil {
                        t.common.errorf("Verify should have failed")
                    }
                })
            }
        }
    }
}

// test_sign_seed_wycheproof tests key generation and signature creation using
// the public mldsa API for seed private key inputs.
// It covers deterministic signature creation with and without pre-hashed mu.
export function test_sign_seed_wycheproof(mutable t: &testing::T) {
    for file in ["mldsa_44_sign_seed_test.json", "mldsa_65_sign_seed_test.json", "mldsa_87_sign_seed_test.json"] {
        let mutable testdata = wycheproof::MldsaSignSeedSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        let params = params_for_alg(testdata.algorithm)
        for tg in testdata.test_groups {
            let seed = wycheproof::must_decode_hex(tg.private_seed)
            let mutable expected_public_key: [byte] = nil
            {
                let (pk, ok) = try_as<string>(tg.public_key)
                if ok {
                    expected_public_key = wycheproof::must_decode_hex(pk)
                }
            }
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (mutable priv, err) = mldsa::new_private_key(params, seed)
                    if err != nil {
                        if should_pass {
                            t.common.fatalf("NewPrivateKey: %v", err)
                        }
                        return
                    }
                    if expected_public_key != nil and not bytes::equal(priv.public_key().bytes(), expected_public_key) {
                        t.common.fatalf("public key mismatch")
                    }
                    if slices::contains(tv.flags, "Randomized") {
                        t.common.skipf("randomized signatures not supported with public API")
                    }
                    run_sign_test(t, priv, tv, should_pass)
                })
            }
        }
    }
}

function run_sign_test(mutable t: &testing::T, mutable priv: &mldsa::PrivateKey, tv: wycheproof::MlDsaSignTestVector, should_pass: boolean) {
    t.common.helper()
    let mutable msg: [byte] = nil
    let mutable μ: [byte] = nil
    let mutable opts = &mldsa::Options {}
    if tv.msg != nil {
        msg = wycheproof::must_decode_hex(*tv.msg)
        if tv.ctx != nil {
            opts.context = wycheproof::must_decode_hex(*tv.ctx) as string
        }
    }
    if tv.mu != nil and *tv.mu != "" {
        μ = wycheproof::must_decode_hex(*tv.mu)
    }
    if msg == nil and μ == nil {
        t.common.fatalf("test vector has neither msg nor mu")
    }
    let mutable sig_msg: [byte] = nil
    let mutable sig_mu: [byte] = nil
    let mutable err_msg: Error = nil
    let mutable err_mu: Error = nil
    if msg != nil {
        (sig_msg, err_msg) = priv.sign_deterministic(msg, opts)
    }
    if μ != nil {
        (sig_mu, err_mu) = priv.sign_deterministic(μ, crypto::MLDSA_MU)
    }
    for e in [err_msg, err_mu] {
        if e != nil {
            if should_pass {
                t.common.fatalf("Sign: %v", e)
            }
            return
        }
    }
    if not should_pass {
        t.common.errorf("Sign unexpectedly succeeded")
        return
    }
    let expected_sig = wycheproof::must_decode_hex(tv.sig)
    let mutable sig = sig_msg
    if sig == nil {
        sig = sig_mu
    }
    if sig_msg != nil and sig_mu != nil and not bytes::equal(sig_msg, sig_mu) {
        t.common.errorf("Sign(msg, ctx) and SignExternalMu(mu) disagree")
    }
    if not bytes::equal(sig, expected_sig) {
        t.common.errorf("signature mismatch")
    }
    let pub = priv.public_key()
    if msg != nil {
        {
            let err = mldsa::verify(pub, msg, sig, opts)
            if err != nil {
                t.common.errorf("Verify of own signature failed: %v", err)
            }
        }
    }
}

// test_mldsa_sign_seed_randomized_wycheproof tests randomized signing with the
// internal testing-only API.
// It covers randomized signature creation with and without pre-hashed mu.
export function test_mldsa_sign_seed_randomized_wycheproof(mutable t: &testing::T) {
    for file in ["mldsa_44_sign_seed_test.json", "mldsa_65_sign_seed_test.json", "mldsa_87_sign_seed_test.json"] {
        let mutable testdata = wycheproof::MldsaSignSeedSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        let new_priv = new_private_key_from_seed_fn(t, testdata.algorithm)
        for tg in testdata.test_groups {
            let seed = wycheproof::must_decode_hex(tg.private_seed)
            let mutable expected_public_key: [byte] = nil
            {
                let (pk, ok) = try_as<string>(tg.public_key)
                if ok {
                    expected_public_key = wycheproof::must_decode_hex(pk)
                }
            }
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (mutable priv, err) = new_priv(seed)
                    if err != nil {
                        if should_pass {
                            t.common.fatalf("NewPrivateKey: %v", err)
                        }
                        return
                    }
                    if expected_public_key != nil and not bytes::equal(priv.public_key().bytes(), expected_public_key) {
                        t.common.fatalf("public key mismatch")
                    }
                    run_randomized_sign_test(t, priv, tv, should_pass)
                })
            }
        }
    }
}

function run_randomized_sign_test(mutable t: &testing::T, mutable priv: &internalmldsa::PrivateKey, tv: wycheproof::MlDsaSignTestVector, should_pass: boolean) {
    t.common.helper()
    let mutable msg: [byte] = nil
    let mutable μ: [byte] = nil
    let mutable ctx: string = ""
    let mutable rnd = ([byte])::with_length(32)
    if tv.msg != nil {
        msg = wycheproof::must_decode_hex(*tv.msg)
        if tv.ctx != nil {
            ctx = wycheproof::must_decode_hex(*tv.ctx) as string
        }
    }
    if tv.mu != nil and *tv.mu != "" {
        μ = wycheproof::must_decode_hex(*tv.mu)
    }
    if tv.rnd != nil and *tv.rnd != "" {
        rnd = wycheproof::must_decode_hex(*tv.rnd)
    }
    if msg == nil and μ == nil {
        t.common.fatalf("test vector has neither msg nor mu")
    }
    let mutable sig_msg: [byte] = nil
    let mutable sig_mu: [byte] = nil
    let mutable err_msg: Error = nil
    let mutable err_mu: Error = nil
    if msg != nil {
        (sig_msg, err_msg) = internalmldsa::testing_only_sign_with_random(priv, msg, ctx, rnd)
    }
    if μ != nil {
        (sig_mu, err_mu) = internalmldsa::testing_only_sign_external_mu_with_random(priv, μ, rnd)
    }
    for e in [err_msg, err_mu] {
        if e != nil {
            if should_pass {
                t.common.fatalf("Sign: %v", e)
            }
            return
        }
    }
    if not should_pass {
        t.common.errorf("Sign unexpectedly succeeded")
        return
    }
    let expected_sig = wycheproof::must_decode_hex(tv.sig)
    let mutable sig = sig_msg
    if sig == nil {
        sig = sig_mu
    }
    if sig_msg != nil and sig_mu != nil and not bytes::equal(sig_msg, sig_mu) {
        t.common.errorf("Sign(msg, ctx) and SignExternalMu(mu) disagree")
    }
    if not bytes::equal(sig, expected_sig) {
        t.common.errorf("signature mismatch")
    }
    let pub = priv.public_key()
    if msg != nil {
        {
            let err = internalmldsa::verify(pub, msg, sig, ctx)
            if err != nil {
                t.common.errorf("Verify of own signature failed: %v", err)
            }
        }
    }
    if μ != nil {
        {
            let err = internalmldsa::verify_external_mu(pub, μ, sig)
            if err != nil {
                t.common.errorf("VerifyExternalMu of own signature failed: %v", err)
            }
        }
    }
}

// test_mldsa_no_seed_wycheproof tests semi-expanded private key inputs
// derive the correct public key using the internal testing-only API.
// We don't perform further signature signing operations as this is covered
// by the seed-form TestSignSeedWycheproof.
export function test_mldsa_no_seed_wycheproof(mutable t: &testing::T) {
    for file in ["mldsa_44_sign_noseed_test.json", "mldsa_65_sign_noseed_test.json", "mldsa_87_sign_noseed_test.json"] {
        let mutable testdata = wycheproof::MldsaSignNoseedSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            let private_key = wycheproof::must_decode_hex(tg.private_key)
            let mutable expected_public_key: [byte] = nil
            {
                let (pk, ok) = try_as<string>(tg.public_key)
                if ok {
                    expected_public_key = wycheproof::must_decode_hex(pk)
                }
            }
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (mutable priv, err) = internalmldsa::testing_only_new_private_key_from_semi_expanded(private_key)
                    if err != nil {
                        if should_pass {
                            t.common.fatalf("TestingOnlyNewPrivateKeyFromSemiExpanded: %v", err)
                        }
                        return
                    }
                    if expected_public_key != nil and not bytes::equal(priv.public_key().bytes(), expected_public_key) {
                        t.common.fatalf("public key mismatch")
                    }
                })
            }
        }
    }
}

function params_for_alg(algorithm: string) -> mldsa::Parameters {
    when algorithm is {
        "ML-DSA-44" => {
            return mldsa::mldsa44()
        }
        "ML-DSA-65" => {
            return mldsa::mldsa65()
        }
        "ML-DSA-87" => {
            return mldsa::mldsa87()
        }
    }
    panic("unknown algorithm: " + algorithm)
}

function new_private_key_from_seed_fn(mutable t: &testing::T, algorithm: string) -> ([byte]) -> (&internalmldsa::PrivateKey, Error) {
    when algorithm is {
        "ML-DSA-44" => {
            return internalmldsa::new_private_key44
        }
        "ML-DSA-65" => {
            return internalmldsa::new_private_key65
        }
        "ML-DSA-87" => {
            return internalmldsa::new_private_key87
        }
    }
    t.common.fatalf("unknown algorithm: %s", algorithm)
    return nil
}
