// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/mldsa/mldsa_test.go
module mldsa_test

import bytes
import crypto
import crypto.fips140
import crypto.internal.cryptotest
import crypto.mldsa as .
import crypto.sha3
import encoding.hex
import flag
import math.rand.v2 as rand
import strings
import testing

let sixty_million_flag = flag::bool("60million", false, "run 60M-iterations accumulated test")

// test_accumulated accumulates 10k (or 100, or 60M) random vectors and checks
// the hash of the result, to avoid checking in megabytes of test vectors.
// 60M in particular is enough to give a 99.9% chance of hitting every value in
// the base field.
// 1-((q-1)/q)^60000000 ~= 0.9992
// If setting -60million, remember to also set -timeout 0.
export function test_accumulated(mutable t: &testing::T) {
    t.run("ML-DSA-44/100", function(t: &testing::T) {
        test_accumulated_inner(t, mldsa44(), 100, "d51148e1f9f4fa1a723a6cf42e25f2a99eb5c1b378b3d2dbbd561b1203beeae4")
    })
    t.run("ML-DSA-65/100", function(t: &testing::T) {
        test_accumulated_inner(t, mldsa65(), 100, "8358a1843220194417cadbc2651295cd8fc65125b5a5c1a239a16dc8b57ca199")
    })
    t.run("ML-DSA-87/100", function(t: &testing::T) {
        test_accumulated_inner(t, mldsa87(), 100, "8c3ad714777622b8f21ce31bb35f71394f23bc0fcf3c78ace5d608990f3b061b")
    })
    if not testing::short() {
        t.run("ML-DSA-44/10k", function(mutable t: &testing::T) {
            t.parallel()
            test_accumulated_inner(t, mldsa44(), 10000, "e7fd21f6a59bcba60d65adc44404bb29a7c00e5d8d3ec06a732c00a306a7d143")
        })
        t.run("ML-DSA-65/10k", function(mutable t: &testing::T) {
            t.parallel()
            test_accumulated_inner(t, mldsa65(), 10000, "5ff5e196f0b830c3b10a9eb5358e7c98a3a20136cb677f3ae3b90175c3ace329")
        })
        t.run("ML-DSA-87/10k", function(mutable t: &testing::T) {
            t.parallel()
            test_accumulated_inner(t, mldsa87(), 10000, "80a8cf39317f7d0be0e24972c51ac152bd2a3e09bc0c32ce29dd82c4e7385e60")
        })
    }
    if *sixty_million_flag {
        t.run("ML-DSA-44/60M", function(mutable t: &testing::T) {
            t.parallel()
            test_accumulated_inner(t, mldsa44(), 60000000, "080b48049257f5cd30dee17d6aa393d6c42fe52a29099df84a460ebaf4b02330")
        })
        t.run("ML-DSA-65/60M", function(mutable t: &testing::T) {
            t.parallel()
            test_accumulated_inner(t, mldsa65(), 60000000, "0af0165db2b180f7a83dbecad1ccb758b9c2d834b7f801fc49dd572a9d4b1e83")
        })
        t.run("ML-DSA-87/60M", function(mutable t: &testing::T) {
            t.parallel()
            test_accumulated_inner(t, mldsa87(), 60000000, "011166e9d5032c9bdc5c9bbb5dbb6c86df1c3d9bf3570b65ebae942dd9830057")
        })
    }
}

function test_accumulated_inner(mutable t: &testing::T, params: Parameters, n: integer, expected: string) {
    let mutable s = sha3::new_shake128()
    let mutable o = sha3::new_shake128()
    let seed = ([byte])::with_length(PRIVATE_KEY_SIZE)
    let msg = ([byte])::with_length(0)
    {
        let mutable i = 0
        while i < n {
            s.read(seed)
            let (mutable dk, mutable err) = new_private_key(params, seed)
            if err != nil {
                t.common.fatalf("NewPrivateKey: %v", err)
            }
            let pk = dk.public_key().bytes()
            o.write(pk)
            let mutable sig: [byte] = nil
            (sig, err) = dk.sign_deterministic(msg, nil)
            if err != nil {
                t.common.fatalf("SignDeterministic: %v", err)
            }
            o.write(sig)
            let mutable pub: &mldsa::PublicKey = nil
            (pub, err) = new_public_key(params, pk)
            if err != nil {
                t.common.fatalf("NewPublicKey: %v", err)
            }
            if *pub != *dk.public_key() {
                t.common.fatalf("public key mismatch")
            }
            {
                let err = verify(dk.public_key(), msg, sig, nil)
                if err != nil {
                    t.common.fatalf("Verify: %v", err)
                }
            }
            i += 1
        }
    }
    let sum = ([byte])::with_length(32)
    o.read(sum)
    let got = hex::encode_to_string(sum)
    if got != expected {
        t.common.errorf("got %s, expected %s", got, expected)
    }
}

function test_all_parameters(mutable t: &testing::T, f: (&testing::T, Parameters) -> unit) {
    for params in [mldsa44(), mldsa65(), mldsa87()] {
        t.run(params.string(), function(t: &testing::T) {
            f(t, params)
        })
    }
}

export function test_generate_key(t: &testing::T) {
    test_all_parameters(t, test_generate_key_inner)
}

function test_generate_key_inner(mutable t: &testing::T, params: Parameters) {
    let (mutable k1, mutable err) = generate_key(params)
    if err != nil {
        t.common.fatalf("GenerateKey: %v", err)
    }
    let mutable k2: &mldsa::PrivateKey = nil
    (k2, err) = generate_key(params)
    if err != nil {
        t.common.fatalf("GenerateKey: %v", err)
    }
    if k1.equal(k2) {
        t.common.errorf("two generated keys are equal")
    }
    let mutable k1x: &mldsa::PrivateKey = nil
    (k1x, err) = new_private_key(params, k1.bytes())
    if err != nil {
        t.common.fatalf("NewPrivateKey: %v", err)
    }
    if not k1.equal(k1x) {
        t.common.errorf("generated key and re-parsed key are not equal")
    }
}

export function test_allocations(mutable t: &testing::T) {
    let mutable expected: float = 7
    if fips140::enabled() {
        expected += 1
    }
    if fips140::version() == "v1.26.0" {
        expected += 3
    }
    cryptotest::skip_test_allocations(t)
    {
        let allocs = testing::allocs_per_run(100, function() {
            let (mutable k, mutable err) = generate_key(mldsa44())
            if err != nil {
                t.common.fatalf("GenerateKey: %v", err)
            }
            let seed = k.bytes()
            let mutable kk: &mldsa::PrivateKey = nil
            (kk, err) = new_private_key(mldsa44(), seed)
            if err != nil {
                t.common.fatalf("NewPrivateKey: %v", err)
            }
            if not k.equal(kk) {
                t.common.fatalf("keys not equal")
            }
            let pk_bytes = k.public_key().bytes()
            let mutable pk: &mldsa::PublicKey = nil
            (pk, err) = new_public_key(mldsa44(), pk_bytes)
            if err != nil {
                t.common.fatalf("NewPublicKey: %v", err)
            }
            let message = "Hello, world!" as [byte]
            let context = "test"
            let mutable sig: [byte] = nil
            (sig, err) = k.sign(nil, message, &Options { context: context })
            if err != nil {
                t.common.fatalf("Sign: %v", err)
            }
            {
                let err = verify(pk, message, sig, &Options { context: context })
                if err != nil {
                    t.common.fatalf("Verify: %v", err)
                }
            }
        })
        if allocs > expected {
            t.common.errorf("expected %0.0f allocations, got %0.1f", expected, allocs)
        }
    }
}

export function test_parameters_identity(mutable t: &testing::T) {
    if mldsa44() != mldsa44() or mldsa65() != mldsa65() or mldsa87() != mldsa87() {
        t.common.errorf("MLDSA*() returned different values across calls")
    }
    if mldsa44() == mldsa65() or mldsa65() == mldsa87() or mldsa44() == mldsa87() {
        t.common.errorf("distinct parameter sets compare equal")
    }
}

// compute_mu reproduces μ = SHAKE256(SHAKE256(pk, 64) || 0x00 || ctxlen || ctx ||
// msg, 64) per FIPS 204, used to drive the External μ signing path.
function compute_mu(pk: [byte], ctx: [byte], msg: [byte]) -> [byte] {
    let mutable tr = sha3::new_shake256()
    tr.write(pk)
    let tr_out = ([byte])::with_length(64)
    tr.read(tr_out)
    let mutable h = sha3::new_shake256()
    h.write(tr_out)
    h.write([0x00, ctx.length() as byte])
    h.write(ctx)
    h.write(msg)
    let out = ([byte])::with_length(64)
    h.read(out)
    return out
}

// FakeSignerOpts is a `crypto::SignerOpts` whose [HashFunc] returns h, used to
// exercise the opts-dispatch paths in `PrivateKey.sign` without going through
// [Options].
struct FakeSignerOpts {
    h: crypto::Hash,
}

export function (f: FakeSignerOpts).hash_func() -> crypto::Hash {
    return f.h
}

export function test_sign(t: &testing::T) {
    test_all_parameters(t, function(mutable t: &testing::T, params: Parameters) {
        let (mutable sk, mutable err) = generate_key(params)
        if err != nil {
            t.common.fatalf("GenerateKey: %v", err)
        }
        let pk = sk.public_key()
        let msg = "test message" as [byte]
        let mutable sig1: [byte] = nil
        (sig1, err) = sk.sign(nil, msg, nil)
        if err != nil {
            t.common.fatalf("Sign(nil opts): %v", err)
        }
        {
            let got = sig1.length()
            if got != params.signature_size() {
                t.common.errorf("len(sig) = %d, want %d", got, params.signature_size())
            }
        }
        {
            let err = verify(pk, msg, sig1, nil)
            if err != nil {
                t.common.errorf("Verify of nil-opts signature with nil opts: %v", err)
            }
        }
        {
            let err = verify(pk, msg, sig1, &Options {})
            if err != nil {
                t.common.errorf("Verify of nil-opts signature with empty Options: %v", err)
            }
        }
        let mutable sig2: [byte] = nil
        (sig2, err) = sk.sign(nil, msg, &Options {})
        if err != nil {
            t.common.fatalf("Sign(&Options{}): %v", err)
        }
        {
            let err = verify(pk, msg, sig2, nil)
            if err != nil {
                t.common.errorf("Verify of empty-Options signature with nil opts: %v", err)
            }
        }
        let mutable sig3: [byte] = nil
        (sig3, err) = sk.sign(nil, msg, FakeSignerOpts { h: 0 })
        if err != nil {
            t.common.fatalf("Sign(fakeSignerOpts{0}): %v", err)
        }
        {
            let err = verify(pk, msg, sig3, nil)
            if err != nil {
                t.common.errorf("Verify of fake-opts signature: %v", err)
            }
        }
        let mutable sig4: [byte] = nil
        (sig4, err) = sk.sign(nil, msg, 0 as crypto::Hash)
        if err != nil {
            t.common.fatalf("Sign(crypto.Hash(0)): %v", err)
        }
        {
            let err = verify(pk, msg, sig4, nil)
            if err != nil {
                t.common.errorf("Verify of Hash(0)-opts signature: %v", err)
            }
        }
        {
            let (_, err) = sk.sign(nil, msg, crypto::SHA256)
            if err == nil {
                t.common.errorf("Sign with crypto.SHA256 opts: want error, got nil")
            }
        }
        {
            let (_, err) = sk.sign_deterministic(msg, crypto::SHA256)
            if err == nil {
                t.common.errorf("SignDeterministic with crypto.SHA256 opts: want error, got nil")
            }
        }
        let mutable det_a: [byte] = nil
        (det_a, err) = sk.sign_deterministic(msg, nil)
        if err != nil {
            t.common.fatalf("SignDeterministic(nil): %v", err)
        }
        let mutable det_b: [byte] = nil
        (det_b, err) = sk.sign_deterministic(msg, &Options {})
        if err != nil {
            t.common.fatalf("SignDeterministic(&Options{}): %v", err)
        }
        if not bytes::equal(det_a, det_b) {
            t.common.errorf("SignDeterministic with nil and &Options{} differ")
        }
        let mutable det_ctx: [byte] = nil
        (det_ctx, err) = sk.sign_deterministic(msg, &Options { context: "ctx" })
        if err != nil {
            t.common.fatalf("SignDeterministic(ctx): %v", err)
        }
        if det_ctx as string == det_a as string {
            t.common.errorf("SignDeterministic with empty and non-empty context match")
        }
        {
            let err = verify(pk, msg, det_ctx, nil)
            if err == nil {
                t.common.errorf("Verify of context signature with empty context: want error, got nil")
            }
        }
        {
            let err = verify(pk, msg, det_ctx, &Options { context: "ctx" })
            if err != nil {
                t.common.errorf("Verify with matching context: %v", err)
            }
        }
        let long_ctx = strings::repeat("x", 256)
        {
            let (_, err) = sk.sign(nil, msg, &Options { context: long_ctx })
            if err == nil {
                t.common.errorf("Sign with 256-byte context: want error, got nil")
            }
        }
        {
            let (_, err) = sk.sign_deterministic(msg, &Options { context: long_ctx })
            if err == nil {
                t.common.errorf("SignDeterministic with 256-byte context: want error, got nil")
            }
        }
        {
            let err = verify(pk, msg, det_a, &Options { context: long_ctx })
            if err == nil {
                t.common.errorf("Verify with 256-byte context: want error, got nil")
            }
        }
        let mutable sig_tampered = bytes::clone(sig1)
        sig_tampered[sig_tampered.length() / 2] ^= 0x01
        {
            let err = verify(pk, msg, sig_tampered, nil)
            if err == nil {
                t.common.errorf("Verify of tampered signature: want error, got nil")
            }
        }
        let mutable msg_tampered = bytes::clone(msg)
        msg_tampered[0] ^= 0x01
        {
            let err = verify(pk, msg_tampered, sig1, nil)
            if err == nil {
                t.common.errorf("Verify of modified message: want error, got nil")
            }
        }
        let mutable sk_other: &mldsa::PrivateKey = nil
        (sk_other, err) = generate_key(params)
        if err != nil {
            t.common.fatalf("GenerateKey: %v", err)
        }
        let mutable sig_other: [byte] = nil
        (sig_other, err) = sk_other.sign_deterministic(msg, nil)
        if err != nil {
            t.common.fatalf("SignDeterministic: %v", err)
        }
        {
            let err = verify(pk, msg, sig_other, nil)
            if err == nil {
                t.common.errorf("Verify of signature from a different key: want error, got nil")
            }
        }
    })
}

export function test_external_mu(t: &testing::T) {
    test_all_parameters(t, function(mutable t: &testing::T, params: Parameters) {
        let (mutable sk, mutable err) = generate_key(params)
        if err != nil {
            t.common.fatalf("GenerateKey: %v", err)
        }
        let mutable pk = sk.public_key()
        let pk_bytes = pk.bytes()
        let msg = "hello mu" as [byte]
        for ctx in ["", "ctx"] {
            let μ = compute_mu(pk_bytes, ctx as [byte], msg)
            let (sig, mutable err) = sk.sign(nil, μ, crypto::MLDSA_MU)
            if err != nil {
                t.common.fatalf("Sign(MLDSAMu, ctx=%q): %v", ctx, err)
            }
            {
                let err = verify(pk, msg, sig, &Options { context: ctx })
                if err != nil {
                    t.common.errorf("Verify of MLDSAMu signature, ctx=%q: %v", ctx, err)
                }
            }
            let mutable det_sig: [byte] = nil
            (det_sig, err) = sk.sign_deterministic(μ, crypto::MLDSA_MU)
            if err != nil {
                t.common.fatalf("SignDeterministic(MLDSAMu, ctx=%q): %v", ctx, err)
            }
            {
                let err = verify(pk, msg, det_sig, &Options { context: ctx })
                if err != nil {
                    t.common.errorf("Verify of deterministic MLDSAMu signature, ctx=%q: %v", ctx, err)
                }
            }
            let mutable det_sig2: [byte] = nil
            (det_sig2, err) = sk.sign_deterministic(μ, crypto::MLDSA_MU)
            if err != nil {
                t.common.fatalf("SignDeterministic(MLDSAMu) second call: %v", err)
            }
            if det_sig as string != det_sig2 as string {
                t.common.errorf("SignDeterministic(MLDSAMu) is not deterministic")
            }
        }
        let μ_a = compute_mu(pk_bytes, "a" as [byte], msg)
        let mutable sig_a: [byte] = nil
        (sig_a, err) = sk.sign(nil, μ_a, crypto::MLDSA_MU)
        if err != nil {
            t.common.fatalf("Sign(MLDSAMu, ctx=a): %v", err)
        }
        {
            let err = verify(pk, msg, sig_a, &Options { context: "b" })
            if err == nil {
                t.common.errorf("Verify of MLDSAMu(ctx=a) signature with ctx=b: want error, got nil")
            }
        }
        let mutable sig_tampered = bytes::clone(sig_a)
        sig_tampered[sig_tampered.length() / 2] ^= 0x01
        {
            let err = verify(pk, msg, sig_tampered, &Options { context: "a" })
            if err == nil {
                t.common.errorf("Verify of tampered MLDSAMu signature: want error, got nil")
            }
        }
        {
            let (_, err) = sk.sign(nil, ([byte])::with_length(32), crypto::MLDSA_MU)
            if err == nil {
                t.common.errorf("Sign(MLDSAMu) with 32-byte input: want error, got nil")
            }
        }
        {
            let (_, err) = sk.sign_deterministic(([byte])::with_length(32), crypto::MLDSA_MU)
            if err == nil {
                t.common.errorf("SignDeterministic(MLDSAMu) with 32-byte input: want error, got nil")
            }
        }
    })
}

export function test_public_key(mutable t: &testing::T) {
    let cases: [struct { params: Parameters, name: string, pk_size: integer, sig_size: integer }] = [struct { params: mldsa::Parameters, name: string, pk_size: integer, sig_size: integer } {
        params: mldsa44(),
        name: "ML-DSA-44",
        pk_size: MLDSA44_PUBLIC_KEY_SIZE,
        sig_size: MLDSA44_SIGNATURE_SIZE,
    }, struct { params: mldsa::Parameters, name: string, pk_size: integer, sig_size: integer } {
        params: mldsa65(),
        name: "ML-DSA-65",
        pk_size: MLDSA65_PUBLIC_KEY_SIZE,
        sig_size: MLDSA65_SIGNATURE_SIZE,
    }, struct { params: mldsa::Parameters, name: string, pk_size: integer, sig_size: integer } {
        params: mldsa87(),
        name: "ML-DSA-87",
        pk_size: MLDSA87_PUBLIC_KEY_SIZE,
        sig_size: MLDSA87_SIGNATURE_SIZE,
    }]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            {
                let got = tc.params.string()
                if got != tc.name {
                    t.common.errorf("Parameters.String() = %q, want %q", got, tc.name)
                }
            }
            {
                let got = tc.params.public_key_size()
                if got != tc.pk_size {
                    t.common.errorf("Parameters.PublicKeySize() = %d, want %d", got, tc.pk_size)
                }
            }
            {
                let got = tc.params.signature_size()
                if got != tc.sig_size {
                    t.common.errorf("Parameters.SignatureSize() = %d, want %d", got, tc.sig_size)
                }
            }
            let (mutable sk, mutable err) = generate_key(tc.params)
            if err != nil {
                t.common.fatalf("GenerateKey: %v", err)
            }
            let mutable pk = sk.public_key()
            {
                let got = pk.parameters()
                if got != tc.params {
                    t.common.errorf("PublicKey.Parameters() = %v, want %v", got, tc.params)
                }
            }
            {
                let got = pk.bytes().length()
                if got != tc.params.public_key_size() {
                    t.common.errorf("len(PublicKey.Bytes()) = %d, want %d", got, tc.params.public_key_size())
                }
            }
            {
                let got = sk.bytes().length()
                if got != PRIVATE_KEY_SIZE {
                    t.common.errorf("len(PrivateKey.Bytes()) = %d, want %d", got, PRIVATE_KEY_SIZE)
                }
            }
            let any_pub = sk.public()
            let (pub2, ok) = try_as<&PublicKey>(any_pub)
            if not ok {
                t.common.fatalf("PrivateKey.Public() = %T, want *PublicKey", any_pub)
            }
            if not pk.equal(pub2) {
                t.common.errorf("PrivateKey.Public() does not equal PublicKey()")
            }
            let mutable sk2: &mldsa::PrivateKey = nil
            (sk2, err) = new_private_key(tc.params, sk.bytes())
            if err != nil {
                t.common.fatalf("NewPrivateKey round-trip: %v", err)
            }
            if not sk.equal(sk2) {
                t.common.errorf("PrivateKey round-trip not equal")
            }
            let mutable pk2: &mldsa::PublicKey = nil
            (pk2, err) = new_public_key(tc.params, pk.bytes())
            if err != nil {
                t.common.fatalf("NewPublicKey round-trip: %v", err)
            }
            if not pk.equal(pk2) {
                t.common.errorf("PublicKey round-trip not equal")
            }
        })
    }
}

export function test_equal_wrong_type(mutable t: &testing::T) {
    let (mutable sk, mutable err) = generate_key(mldsa44())
    if err != nil {
        t.common.fatalf("GenerateKey: %v", err)
    }
    if sk.equal("not a key") {
        t.common.errorf("PrivateKey.Equal(string) = true, want false")
    }
    if sk.equal(nil as &PublicKey) {
        t.common.errorf("PrivateKey.Equal(*PublicKey) = true, want false")
    }
    if sk.public_key().equal("not a key") {
        t.common.errorf("PublicKey.Equal(string) = true, want false")
    }
    if sk.public_key().equal(nil as &PrivateKey) {
        t.common.errorf("PublicKey.Equal(*PrivateKey) = true, want false")
    }
    let mutable sk2: &mldsa::PrivateKey = nil
    (sk2, err) = generate_key(mldsa44())
    if err != nil {
        t.common.fatalf("GenerateKey: %v", err)
    }
    if sk.equal(sk2) {
        t.common.errorf("two random PrivateKeys are Equal")
    }
    if sk.public_key().equal(sk2.public_key()) {
        t.common.errorf("two random PublicKeys are Equal")
    }
}

export function test_invalid_parameters(mutable t: &testing::T) {
    let zero: Parameters = mldsa::Parameters {}
    {
        let (_, err) = generate_key(zero)
        if err == nil {
            t.common.errorf("GenerateKey(zero Parameters): want error, got nil")
        }
    }
    {
        let (_, err) = new_private_key(zero, ([byte])::with_length(PRIVATE_KEY_SIZE))
        if err == nil {
            t.common.errorf("NewPrivateKey(zero Parameters): want error, got nil")
        }
    }
    {
        let (_, err) = new_public_key(zero, ([byte])::with_length(MLDSA44_PUBLIC_KEY_SIZE))
        if err == nil {
            t.common.errorf("NewPublicKey(zero Parameters): want error, got nil")
        }
    }
}

export function test_invalid_size(mutable t: &testing::T) {
    test_all_parameters(t, function(mutable t: &testing::T, params: Parameters) {
        {
            let (_, err) = new_private_key(params, ([byte])::with_length(PRIVATE_KEY_SIZE - 1))
            if err == nil {
                t.common.errorf("NewPrivateKey with short seed: want error, got nil")
            }
        }
        {
            let (_, err) = new_private_key(params, ([byte])::with_length(PRIVATE_KEY_SIZE + 1))
            if err == nil {
                t.common.errorf("NewPrivateKey with long seed: want error, got nil")
            }
        }
        {
            let (_, err) = new_public_key(params, ([byte])::with_length(params.public_key_size() - 1))
            if err == nil {
                t.common.errorf("NewPublicKey with short encoding: want error, got nil")
            }
        }
        {
            let (_, err) = new_public_key(params, ([byte])::with_length(params.public_key_size() + 1))
            if err == nil {
                t.common.errorf("NewPublicKey with long encoding: want error, got nil")
            }
        }
        let (mutable sk, mutable err) = generate_key(params)
        if err != nil {
            t.common.fatalf("GenerateKey: %v", err)
        }
        let msg = "test message" as [byte]
        let mutable sig: [byte] = nil
        (sig, err) = sk.sign_deterministic(msg, nil)
        if err != nil {
            t.common.fatalf("SignDeterministic: %v", err)
        }
        {
            let err = verify(sk.public_key(), msg, sig[..<sig.length() - 1], nil)
            if err == nil {
                t.common.errorf("Verify with short signature: want error, got nil")
            }
        }
        {
            let err = verify(sk.public_key(), msg, sig.appending(0), nil)
            if err == nil {
                t.common.errorf("Verify with long signature: want error, got nil")
            }
        }
    })
    let (mutable sk65, err) = generate_key(mldsa65())
    if err != nil {
        t.common.fatalf("GenerateKey(MLDSA65): %v", err)
    }
    {
        let (_, err) = new_public_key(mldsa44(), sk65.public_key().bytes())
        if err == nil {
            t.common.errorf("NewPublicKey(MLDSA44, MLDSA65 encoding): want error, got nil")
        }
    }
}

export function test_uninitialized(mutable t: &testing::T) {
    t.run("Verify", function(mutable t: &testing::T) {
        let msg = "attacker-controlled message" as [byte]
        let sig = ([byte])::with_length(MLDSA44_SIGNATURE_SIZE)
        let cases: [struct { name: string, fn: () -> Error }] = [struct { name: string, fn: () -> Error } { name: "empty signature/nil opts", fn: function() -> Error {
            let mutable pk: PublicKey = mldsa::PublicKey {}
            return verify(&pk, msg, nil, nil)
        } }, struct { name: string, fn: () -> Error } { name: "empty signature/empty opts", fn: function() -> Error {
            let mutable pk: PublicKey = mldsa::PublicKey {}
            return verify(&pk, msg, nil, &Options {})
        } }, struct { name: string, fn: () -> Error } { name: "zero length signature", fn: function() -> Error {
            let mutable pk: PublicKey = mldsa::PublicKey {}
            return verify(&pk, msg, [], nil)
        } }, struct { name: string, fn: () -> Error } { name: "full length signature", fn: function() -> Error {
            let mutable pk: PublicKey = mldsa::PublicKey {}
            return verify(&pk, msg, sig, nil)
        } }, struct { name: string, fn: () -> Error } { name: "full length signature/with context", fn: function() -> Error {
            let mutable pk: PublicKey = mldsa::PublicKey {}
            return verify(&pk, msg, sig, &Options { context: "ctx" })
        } }]
        for c in cases {
            t.run(c.name, function(mutable t: &testing::T) {
                let (err, panicked) = call(c.fn)
                if panicked != nil {
                    t.common.errorf("Verify panicked: %v", panicked)
                }
                if err == nil {
                    t.common.error("Verify accepted uninitialized PublicKey, want error")
                }
            })
        }
    })
    let sign_funcs: [struct { name: string, sign: (&PrivateKey, [byte], crypto::SignerOpts) -> ([byte], Error) }] = [struct { name: string, sign: (&mldsa::PrivateKey, [byte], crypto::SignerOpts) -> ([byte], Error) } { name: "Sign", sign: function(mutable sk: &PrivateKey, msg: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
        return sk.sign(nil, msg, opts)
    } }, struct { name: string, sign: (&mldsa::PrivateKey, [byte], crypto::SignerOpts) -> ([byte], Error) } { name: "SignDeterministic", sign: function(mutable sk: &PrivateKey, msg: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
        return sk.sign_deterministic(msg, opts)
    } }]
    for f in sign_funcs {
        t.run(f.name, function(mutable t: &testing::T) {
            let msg = "message" as [byte]
            let cases: [struct { name: string, fn: () -> Error }] = [struct { name: string, fn: () -> Error } { name: "nil opts", fn: function() -> Error {
                let mutable sk: PrivateKey = mldsa::PrivateKey {}
                let (_, err) = sk.sign(nil, msg, nil)
                return err
            } }, struct { name: string, fn: () -> Error } { name: "empty opts", fn: function() -> Error {
                let mutable sk: PrivateKey = mldsa::PrivateKey {}
                let (_, err) = sk.sign(nil, msg, &Options {})
                return err
            } }, struct { name: string, fn: () -> Error } { name: "typed nil opts", fn: function() -> Error {
                let mutable sk: PrivateKey = mldsa::PrivateKey {}
                let (_, err) = sk.sign(nil, msg, nil as &Options)
                return err
            } }, struct { name: string, fn: () -> Error } { name: "mu opts", fn: function() -> Error {
                let mutable sk: PrivateKey = mldsa::PrivateKey {}
                let (_, err) = sk.sign(nil, msg, MuOptions {})
                return err
            } }]
            for c in cases {
                t.run(c.name, function(mutable t: &testing::T) {
                    let (err, panicked) = call(c.fn)
                    if panicked != nil {
                        t.common.errorf("panicked: %v", panicked)
                    }
                    if err == nil {
                        t.common.error("accepted zero-value PrivateKey, want error")
                    }
                })
            }
        })
    }
    t.run("TypedNilOptions", function(mutable t: &testing::T) {
        let (mutable sk, err) = generate_key(mldsa44())
        if err != nil {
            t.common.fatal(err)
        }
        let msg = "message" as [byte]
        t.run("SignDeterministic", function(mutable t: &testing::T) {
            let (want, err) = sk.sign_deterministic(msg, nil)
            if err != nil {
                t.common.fatalf("SignDeterministic(nil opts): %v", err)
            }
            let mutable got: [byte] = nil
            let (_, panicked) = call(function() -> Error {
                let mutable err: Error = nil
                (got, err) = sk.sign_deterministic(msg, nil as &Options)
                return err
            })
            if panicked != nil {
                t.common.fatalf("SignDeterministic(typed-nil opts) panicked: %v", panicked)
            }
            if not bytes::equal(got, want) {
                t.common.error("SignDeterministic(typed-nil opts) != SignDeterministic(nil opts)")
            }
        })
        t.run("Sign", function(mutable t: &testing::T) {
            let mutable sig: [byte] = nil
            let (_, panicked) = call(function() -> Error {
                let mutable err: Error = nil
                (sig, err) = sk.sign(nil, msg, nil as &Options)
                return err
            })
            if panicked != nil {
                t.common.fatalf("Sign(typed-nil opts) panicked: %v", panicked)
            }
            {
                let err = verify(sk.public_key(), msg, sig, nil)
                if err != nil {
                    t.common.errorf("signature made with typed-nil opts does not verify under empty context: %v", err)
                }
            }
        })
    })
}

function call(fn: () -> Error) -> (Error, any) {
    let mutable err: Error = nil
    let mutable panicked: any = nil
    defer function() {
        panicked = recover()
    }()
    err = fn()
    return (err, nil)
}

struct MuOptions {}

export function (MuOptions).hash_func() -> crypto::Hash {
    return crypto::MLDSA_MU
}

export function benchmark_sign(mutable b: &testing::B) {
    b.run("ML-DSA-44", function(b: &testing::B) {
        benchmark_sign_inner(b, mldsa44(), benchmark_messages_mldsa44)
    })
    b.run("ML-DSA-65", function(b: &testing::B) {
        benchmark_sign_inner(b, mldsa65(), benchmark_messages_mldsa65)
    })
    b.run("ML-DSA-87", function(b: &testing::B) {
        benchmark_sign_inner(b, mldsa87(), benchmark_messages_mldsa87)
    })
}

function benchmark_sign_inner(mutable b: &testing::B, params: Parameters, mutable messages: [string]) {
    let seed = ([byte])::with_length(32)
    let (mutable priv, err) = new_private_key(params, seed)
    if err != nil {
        b.common.fatalf("NewPrivateKey: %v", err)
    }
    rand::shuffle(messages.length(), function(i: integer, j: integer) {
        (messages[i], messages[j]) = (messages[j], messages[i])
    })
    let mutable i = 0
    while b.loop() {
        let msg = messages[i]
        {
            i += 1
            if i >= messages.length() {
                i = 0
            }
        }
        priv.sign_deterministic(msg as [byte], nil)
    }
}

export function benchmark_verify(mutable b: &testing::B) {
    b.run("ML-DSA-44", function(b: &testing::B) {
        benchmark_verify_inner(b, mldsa44())
    })
    b.run("ML-DSA-65", function(b: &testing::B) {
        benchmark_verify_inner(b, mldsa65())
    })
    b.run("ML-DSA-87", function(b: &testing::B) {
        benchmark_verify_inner(b, mldsa87())
    })
}

function benchmark_verify_inner(mutable b: &testing::B, params: Parameters) {
    let (mutable priv, mutable err) = generate_key(params)
    if err != nil {
        b.common.fatalf("GenerateKey: %v", err)
    }
    let msg = ([byte])::with_length(128)
    let mutable sig: [byte] = nil
    (sig, err) = priv.sign_deterministic(msg, &Options { context: "context" })
    if err != nil {
        b.common.fatalf("SignDeterministic: %v", err)
    }
    let pub = priv.public_key().bytes()
    b.run("Whole", function(mutable b: &testing::B) {
        while b.loop() {
            let (pk, err) = new_public_key(params, pub)
            if err != nil {
                b.common.fatalf("NewPublicKey: %v", err)
            }
            {
                let err = verify(pk, msg, sig, &Options { context: "context" })
                if err != nil {
                    b.common.fatalf("Verify: %v", err)
                }
            }
        }
    })
    b.run("Precomputed", function(mutable b: &testing::B) {
        let (pk, err) = new_public_key(params, pub)
        if err != nil {
            b.common.fatalf("NewPublicKey: %v", err)
        }
        while b.loop() {
            {
                let err = verify(pk, msg, sig, &Options { context: "context" })
                if err != nil {
                    b.common.fatalf("Verify: %v", err)
                }
            }
        }
    })
}

export function benchmark_keygen(mutable b: &testing::B) {
    b.run("ML-DSA-44", function(mutable b: &testing::B) {
        while b.loop() {
            new_private_key(mldsa44(), ([byte])::with_length(32))
        }
    })
    b.run("ML-DSA-65", function(mutable b: &testing::B) {
        while b.loop() {
            new_private_key(mldsa65(), ([byte])::with_length(32))
        }
    })
    b.run("ML-DSA-87", function(mutable b: &testing::B) {
        while b.loop() {
            new_private_key(mldsa87(), ([byte])::with_length(32))
        }
    })
}

let benchmark_messages_mldsa44 = [
    "BUS7IAZWYOZ4JHJQYDWRTJL4V7", "MK5HFFNP4TB5S6FM4KUFZSIXPD", "DBFETUV4O56J57FXTXTIVCDIAR",
    "I4FCMZ7UNLYAE2VVPKTE5ETXKL", "56U76XRPOVFX3AU7MB2JHAP6JX", "3ER6UPKIIDGCXLGLPU7KI3ODTN",
    "JPQDX2IL3W5CYAFRZ4XUJOHQ3G", "6AJOEI33Z3MLEBVC2Q67AYWK5L", "WE3U36HYOPJ72RN3C74F6IOTTJ",
    "NMPF5I3B2BKQG5RK26LMPQECCX", "JRGAN2FA6IY7ESFGZ7PVI2RGWA", "UIKLF6KNSIUHIIVNRKNUFRNR4W",
    "HA252APFYUWHSZZFKP7CWGIBRY", "JFY774TXRITQ6CIR56P2ZOTOL6", "ZASYLW5Y3RAOC5NDZ2NCH5A4UY",
    "42X4JXNPXMFRCFAE5AKR7XTFO7", "YAHQUWUH534MUI2TYEKQR7VR3A", "HBP7FGEXGSOZ5HNOVRGXZJU2KG",
    "HG4O7DCRMYMQXASFLMYQ6NMIXK", "2KPQMDZKS65CLJU4DHTMVV5WI3", "G6YSUTEX4HHL44ISK2JVVK45BV",
    "PUJGPEQUBQM3IK2EXDQFJ2WGBG", "PNS6HMQAWA3RORSMSNEUAINMIR", "L35MZS4XYIJK453OFXCZG4WHIK",
    "CRY54YZMFRF6JTB3FPNNBWPUOG", "Y25TSZBWGU4HJCRMWZHAWXQ2DN", "23W64TW3AKZPKCM4HMKEHFI6VQ",
    "PWQAOZ24B4VLNEQR4XKN7LZHDI", "YINPDR3ZSAKPPXP6J6VAXHIPYO", "JDBB52ZRAB3PYBPNE7P4COY5PJ",
    "4DYU52LQLVG3LTREOTLBCJK3XC", "AB45MV6RKUGPCW4EUK7DX23MJX", "HEJSITE5K7J6YJ74OEATVTCERV",
    "ZKI5QCFCGM26UK7F5KYTENXKD2", "VH5G3ZLF5XC22QAEJ6JDGOBE5Y", "HYGXFHH3JW5SENG26MXLL54IGV",
    "MJUCRL36JZ757UYHBFPCJBPZRH", "IBH3T6NAVLCJQBYSVHAQFUITYA", "VMWCS7JMIMFQB6TPRAMOUXIKWD",
    "SXRPGPNNW2MMBKQS3HJURIQ3XV", "YPPYMJZW6WYXPSCZIPI57NTP5L", "N3SH6DUH6UOPU7YMQ6BJJEQSPI",
    "Q243DGA6VC6CW66FFUAB5V3VLB", "OUUBXEU4NJBRN5XZJ7YQUPIZLA", "H5TWHVGC7FXG6MCKJQURD3RNWG",
    "OONG2ZZ7H3P5BREEEURNJHBBQG", "HWROSSRTBCQOAIQAY5S4EQG4FX", "AJW6PW62JQNU72VKGIQMPBX64C",
    "OXECVUVAWBBBXGGQGQBTYVEP4S", "M5XN6V2LQJDEIN3G4Z6WJO6AVT", "NHGJUX3WGRTEIRPFWC2I467ST4",
    "SEOADTJDKAYYLDSC4VAES2CRDJ", "J5AT674S577ZFGEURNIAGYOHKW", "VJQVNMGHG4ITFX2XSPSDEWVZWD",
    "ZWY3KJPXTAVWWVHNAJDUXZ52TG", "HY46PBUGP4EMH34C6Q56MO7CJP", "MQTUO7CF6R6CRJPVV6F673M6VW",
    "35Z2Z5KV2RBJPQ7OZ24ZJE6BKR", "OVUEVXBLCU2BBY25QP5WJACDIX", "LNJX7PCLYL35WYJBW6CTXENPUU",
    "IH7E766LCENOQ5ZKZVCMLEPACU", "T2HZFGDDSFQ6YADB52NIFLBFEV", "RHQUJMN4MB5SYY4FP4ARZH52QJ",
    "W7GZC5ZM63UF2EJ7OC4WJM3OTH", "T2NHNFVOMICY33AQZSR53HXFQ6", "7ZVB4Y4K4Y2VAM5NC7HHAJNZIB",
    "UX2I4VF62XJGP2XTNN6LDKXTOH", "HJAMJR5RQTQW7JMW7ZLPRBZE7E", "HKWSKX7MB5346PHYNWNBAYDSYK",
    "BVWSB75HFLLE45MWA6EPHPTCFR", "YDH2J6NMM7UINHGUOPIUI7PSSR", "SYQPZLK52HMUAQFMVHGRJYKBEY",
    "7AA6UQFGSPBGNUDPLWXSGNKKPP", "AYXRJGRWZ5S3QOEDVWYHHCICHV", "KFJYAWO7IATSBCSTDUAA5EPFAN",
    "3JABTLB6T2ICHGVT3HXZZ3OAIT", "WCM3IBOCQJ36WSG627CCNK3QA7", "5FB5H3BZN2J4RGR2DUW7M37NKZ",
    "VKDDAD3BVOMPSNEDGIRHKX5S6R", "LFH5HVUR726OSFD3YVYM3ZHEIH", "Y4ETQB2KZVFB4M7SALLCTHX2FB",
    "E6SAU3C25MO2WBBVBKCKP2N4ZE", "3JA54Q3NEKURB5EAPL2FOFIESD", "FZPBW7BIQIW3FTKQD4TLKNWLMD",
    "LY5W6XFA2ZRI53FTUJYGWZ5RX6", "QID236JY3ICR55O5YRED33O7YT", "HDRU3L6MFEBCBQFNLF5IRPMOAL",
    "232ANKJBDBG4TSKQ7GJMWTHT23", "CDWE3CELZM5AOJGYEFHMUNSP5O", "7LNJRBOKN6W7RXUU34MDJ2SNKL",
    "S3IZOADTW2A6E5IGRO5WKX7FVH", "ZAISTLXC55EBMTN6KZ6QX5S7OS", "4Z5ZIVCMFR2PY2PY4Z47T4YPYA",
    "NE36L53Z6AMYQU7Q5REFUF76MK", "WND5UP5M6KWPBRFP5WIWTOWV3I", "7OC54DLFWMADJEMKEJ3Y2FMMZS",
    "BWJVZHGEN43ULNIOZCPZOB64HG", "VDFPQSR7RE54A75GT4JDZY5JK2", "HFCD5EPBZBSVMXIDA47DZ6MRD6",
    "RNBVFIUUJUM7EHRE3VNWSTORGO", "VO5NLQJBR22CRRYUETGTU6JLMR", "RZOMNFHBTL6HMGWH4PEEDASK7U",
    "QL73UBTOLK5O2TW43YWAIKS6T3", "NE3QVSMWS5G3W5C3BMKTJNMI2L", "YHI6EYQ4GZMB2QPGHPUG2ZUOEL",
    "6MBATW7MFNRUQBFD3GM35B7YPM", "AIYRY6P5T4XU44CGVPEV6W43FR", "MIAQ2FHXMAPY5NXSS45VRDPRMG",
    "2SNLHQYKK2K6NSWOF6KPGZ3CPC", "RVBHIQO5LH77ZWEAO3SVL72M2V", "XXTGJCJNRSNLE7ARAH2UU6LVKR",
    "DQMGILY5IDMWN5OYQYYXH26ZGR", "627VTXXMM455KMTFNUUTKNFXPY", "HC7IBFGLZCWGUR4K7REPMPW6W4",
    "CHL6JRQUS7D4NML3PFT37PPZAA", "Y767HXJAGJ75KE3JLO4DTLQIXC", "NTIODXI5I7TF2KXXWXOAYGT7G4",
    "PKZYEK2WAI4D4HEYYZH6H5IOMP", "FG6J6G7HZDEDF4JQBQOTC7RQGZ", "3VHM2VZU77Y25E3UUYZJLB2QLA",
    "WRZQJQW7ARH4DXYHVLCJ4HRTTB", "LQXKV5HD2AZHENSJ2VFLJ5YU5L", "MF6Q4OA2EN6TG6BUDK7RWCQNPU",
    "3USKYKPC5CB3EC4ZRMZVE3R2UO", "3WICO2GVS3IRBFUHNDLNKWVP7N", "P6ZR2UZZOVUZKT4KUS5WICW5XE",
    "PYPZUU76RYVOUZGUUX33HLDKYA", "2FTSURHV34VYTVIUU7W6V5C3NK", "YABDYMGXS2MD2CYF3S4ALG4FLG",
    "MHIBDH25RRPWV3P4VAWT6SAX3I", "OINSMWJQ2UTOOKZ3X6ICXXBQR7", "PFTQS7JNU2Q3Q6L4CGBXVLOYNE",
    "A4MZ7CCVYQUDJ2AFHNXBBQ3D24", "CPUB5R3ORTCMSMCLUQURE6AN5O", "NF5E7U3DFTXWFFXXHUXTEP4VZQ",
    "AWB5WDFERWSSJG53YGJMDORQKR", "U5JQUILKD6SEL6LXAMNFZP6VSW", "M45NLOAFLO74EJKG5EXNET6J5Y",
    "P2KTEUMZ5DZZMYSPOHDR2WJXAN", "KVO7AXZNFBUBPYLOTZQQ42TFNS", "WGJJ7SAEV6SBBWWYS4BTLD63WM",
    "Y6GURVDV4ESRBPWSTV25T4PE4K", "ESK7MPFPUZ5ZAQ52RP4SQIYCCC", "623M3CIABZ3RANERQ2IREXAVYO",
    "OQ4CQCFO42RS4BMMSGSDLUTOQO", "AMFHRDVGM6G2TIR3TKIFGFSDVM", "7VVSGGCVC53PLOYG7YHPFUJM5X",
    "Z3HMESVL7EZUSZNZ33WXEBHA2N", "AWWVRQD5W7IBSQPS26XOJVDV5H", "OQBZ5ZST3U3NZYHSIWRNROIG6L",
    "II573BW7DJLBYJSPSYIABQWDZD", "MOKXOQFOCUCLQQH4UKH2DPE7VN", "XR54NGUOU6BBUUTINNWBPJ35HX",
    "DNK36COZGFXI6DY7WLCNUETIRT", "R5M2PV7E3EHEM3TLGRCL3HSFMC", "ITKENZQYDQMZFCUPOT7VF3BMU7",
    "5GDCB74PPPHEP5N5G3DVRCYT7R", "ZMKXVRPLI5PY5BDVEPOA3NQZGN", "GBLIALWTHTUDTOMDERQFVB77CS",
    "VKRTTXUTFOK4PJAQQZCCT7TV3T", "ZJBUJJ4SW62BXOID3XO2W2M2PF", "SKWT5T6QJTCD3FCINIK22KMVBJ",
    "EHINNU6L33HRLOOJ3A2XFJSYQL", "N4HRQJEFPAT5SU3YPO74WSMQIR", "TGPTZ3ENMFWB5CZKJFR5WHIRI4",
    "O4HNFTAUJJ2LZPQXPXRAXOVABA", "4JVB5STP2YG5GYOXDWIF4KCKFB", "MY554X3YZHBECLHNNZ7A3SPJTU",
    "ASCJMAH7VCQAD2QJSWXPSVSM3H", "NBNGL5DZ623KCG2JNZFGZMZ7KD", "KGMZSW35AEQOJ6FA7IR7BHZI52",
    "Q7QUHHS4OJFMJ4I3FY6TDKSMZQ", "MZAE7TOEXAS76T7KIC73FEYRU4", "2BVESR3REAWADCGYOYM7T646RG",
    "EK3L2ORP4LT3HU3EMXDSQWFOKJ", "3X4A6VMGMIDLVK72FZSDHSERWY", "I3UHWI6M6HQFRBSQ6W2SABUNUP",
    "REKPXW4DIB4MTKMPHN3RBVHVME", "W37FNFZE35NX65Z7CVQ7L5U4L5", "4AGYK6U2KP6RAOADCBUDDCBECV",
    "IXM4SFQUDW2NOTXZIPWTNGET3F", "6YE4G3VELF27MN3Z5B4VIQ3XYK", "LPOZCPZAG3MD47MIWGR4FIOCDH",
    "WGREKUL2LD7C7SYGKH7APIY2A6", "WWW277FKTKUXQMP4BECSRHLWJI", "UYE4IQPMSTXVQG7EJALKWWEGDN",
    "TIV2L5Z6K7SNGNUVWSNKTAF4UE", "I3FQOAW3PINUK26P62HCX657FO"
]

let benchmark_messages_mldsa65 = [
    "NDGEUBUDWGRJJ3A4UNZZQOEKNL", "ACGYQUXN4POOFUENCLNCIPHFAZ", "Z3XETEYKROVJH7SIHOIAYCTO42",
    "DXWCVCEFULV7XHRWHJWSEXWES7", "BCR2D5PNLGFYX6B3QFQFV23JZP", "2DVP5HNG54ES64QK4D37PWUYTJ",
    "UJM4ADPJLURAIQH4XA6QYUGNJ6", "B5WRCIPK5IVZW52R6TJOKNPKZH", "7QNL6JTSP62IGX6RCM2NHRMTKK",
    "EJSZQYLM7G7AJCGIEVBV2UW7NN", "UFNA2NKJ3QFWNHHL5CXZ4R5H46", "QZAXRTT3E4DOGVTJCOTBG3WXQV",
    "KH2ETOYZO5UHIHIKATWJMUVG27", "V5HVVQTOWRXZ2PB4XWXSEKXUN5", "5LA7NAFI2LESMH533XY45QVCQW",
    "SMF4TWPTMJA2Z4F4OVETTLVRAY", "FWZ5OJAFMLTQRREPYF4VDRPPGI", "OK3QMNO3OZSKSR6Q4BFVOVRWTH",
    "NQOVN6F6AOBOEGMJTVMF67KTIJ", "CCLC4Y6YT3AQ3HGT2QNSYAUGNV", "CAZJHCHBUYQ6OKZ7DMWMDDLIZQ",
    "LVW5XDTHPKOW5D452SYD7AFO6Q", "EYA6O6FTYPC6TRKZPRPX5N2KQ4", "Z6SGAEZ2SAAZHPQO7GL7CUMBAG",
    "FKUCKW6JQVF4WQYXUSXYZQMAVY", "LN2KDF4DANPE4SC4GKJ4BES3IZ", "AVCRTWB6ALOQHY34XI7NTMP2JH",
    "A5WHIS6CBWPCYIEC6N2MBAOEZ6", "JC2BH476BXUQFIDA6UCR5V4G4F", "NU6XH6VLSSFHVSRZCYXPFYKYCD",
    "GSUXVZBDDYSZYFGXNP6AZW3PTC", "XJPRNJ26XP4MIYH2Q7M7MPZ73M", "INUTUP3IRFWIIT23DNFTIYKCFY",
    "T4KH7HKLEYGXHBIRFGFCRUZCC4", "GGQX4JFVWZHE5Y73YTLMSSOXNS", "BUA4Q3TQZGLVHMMJU62GQOSHLV",
    "WXW3SJXLSZO2MYF4YFIMXL2IQP", "Q32XBVVGFQTSXAIDJE6XSEPRZG", "6TEXT6SA7INRCTDSCSVZJEQ2YG",
    "ZBN4UL43C3SJIG4HYR236PXCVS", "TVWPLLC7NROBREWOM75VA3XCR3", "CCDGL2FURLBABQ4IJBYCB75JFR",
    "XBZGCOVTZHCPAARBTMAKPIE6GJ", "TPRAENJ7I54XRIVH6LL6FDIA3I", "RKOM3PHFILPIIQZL4ILQWGRYWI",
    "CEEZIZ2WUXHQQFATYYGQ3ZDBTI", "SLKOVAP6WLIVJBVU7VZG3ZGEOW", "TWMCLJJSWEEQQPQGGDKEJ5SU2R",
    "IFMUXXCD2LC7IGQLZ2QEK5UOQ2", "C7IWFEBHW2CXN4XBJS7VLWH3VK", "7KJYUEW3F264727TM4LE6RMGDO",
    "BPG2XAPBMBTA4VMPUM7IZVZPK3", "Y5X577BWRZNPLNUHJVSKGMUXYB", "ZCKMKM23E4IUPTNQDFN2LTLZVX",
    "4RKK223JNBDAP4G5DOAHHZ3VNO", "5UZ3TQZHZT22ISTB4WJEVO6MC4", "YMVS4HFSJ32CRZRL23PXZUEJFJ",
    "UQEUJUTPSZLZARNBXWMCTMHPFF", "CZAAZ5WK7EIPMW7NA3EZNNBF45", "227PBHH23WM7F2QLEZSPFYXVW4",
    "YUYS2J5CRFXZ4J4KJT2ZKIZVW3", "MFLHZJOZV44SN4AH6OJ3QZWM2O", "H2B3CRBCXYN7QWDGYUPHQZP23A",
    "T4L6YWQUQ3CTACENAJ5WUXZWFH", "N723H6MUGPZSRZ72C635OD4BP7", "NI4TUMVA6LQPQV2TXPN4QOIGBZ",
    "CQI3S4LSTQASSJJVZXEFPOVW7K", "ANPY4HJ64LLSB3GK2R4C6WDBS3", "RGWQCZKQLMT5FZRDE4B3VMASVK",
    "Q3WCCF2HA3CA4WWRJBMGBW7WI7", "2AKJRXFHXLUQPOXPTLSZN5PW4A", "IJWOOTI4N7RWXJIHAPXN6KEWEN",
    "4D53T6N6ATOVTD4LKSTAAWBJMU", "B4G5HDD6RITG6NIH6FXCRZDYZM", "TJCDFKMRUY2OG6KRSMNVCGQFUP",
    "PB33IHQKALAY6H6GVBVLI6ZRXK", "SCCWGW2J5S4WL4FTTMQ435F6DB", "ZVJH2HSMTLHGXMGPMXLJCKCLLE",
    "62LG37U6JXR77YRZQQCDSBHVCS", "BU4CBWOXQ352TEOKIXO245ID4O", "UEZOH7KEIODSEVRUF6GMWGA2RB",
    "IPJWROME4GM66CGLUWP5BJ4SX6", "355GDC7TG64AZJ7IJX6K62KZCZ", "AHTFKX3V7XUB3EWOMQVCGZYGUE",
    "N4RV2GKXJ4SPHHJ52Z7K5EGLER", "ZY7V7NE5F66XHDHWM6YNFEWZA6", "DIKFO5KAVT4WAP7BOEFM56ZUSR",
    "4TDFOFKDAPIOM3MU5GD7NPXNWQ", "AD7YZO756HDK6YWFILAKW3JWA7", "NUA53JS2ZK2BGHH3A7BJTJZYW7",
    "QLCNC3AQNKLRMSYR62WQSQP5VI", "SJ7OBS7ZYXSGXOYXPE5KW2XKN6", "44HBMOGMIMJS63CEXQU7FCXE2E",
    "KCK3J7ZL6QF4SLHHSWTJURK7PG", "HLH4CLUGBSOOBSS3BPO62N5MC3", "3FNS4GITO6OEUBAVDDXK4WOBTD",
    "IAC3K3I4AQGY3G6UHG7PL2N6TE", "KUKLNH74POJI5DYAEWUD7RABTQ", "ETM6N7VU3GBSQ7P5MCD6UF3E3S",
    "IZITM5NYBGJZLSI3BI4VEMW43U", "46OPQU4LL6N3Z2U7KYPKUMBAGI", "EV7YZ5DMAV7VKYJQUFSRD37GPP",
    "AV7W2PGYDJIAKLFVEBL6BXQSGC", "M2FOX5QZEZKV4QXKPI5XUZDHEM", "R4IFPLVMOVYCHRTR6LXAUGP3LL",
    "JGH6XJUMP4DRVAM27P2JNOKXVO", "D2XN3ZLLU6VFPMDYM7NBHSQEOI", "2PO3BYENOMQK6SHQDCFSRPJQI3",
    "IBVQ7U3QEUC6PQRE4PV53JTZTK", "ZBCOX4P7NG2IXXFB2R43MG2SLV", "5NJDPQVVDO7ADNZ2CV7L6QBNGZ",
    "V7ASFIIYUMXFGW4B7ZM6LOGUTE", "PX5IJZ7W2LUPKM6YN4PMZ43ZLM", "AYK7SZ23DHC7Q56MWAJXBG76LB",
    "UYCAPXJM4HNGKLIDSZ4NCEDJLN", "UWMDZ3C2ODLACKGJPGETNQ3TA4", "Q6OI6R3WYYJ4CCZCDJBQMCRCZR",
    "LCMJHLP7354APCEGPKE7HHWTWB", "N7T7ZKOYPAMEYTTDOWZNCN6PRD", "UZADPU4UNHAF7L7LQDMTKA2EQH",
    "DC2OEPQDECVLRVNNCS6BMH4CRA", "37IZ427XHUMZ66EJ62U2YEZDAC", "6BCZDQZDPZLS5OGESKNUBPSSFV",
    "ST2LEMJ4OLQ32TJTLH2WCWT4WA", "GA2TL4SFLEW4G2B5PQMIKJT5XG", "L7PPBIET26EH7LQTLEFC4I4EIA",
    "6YSM7MC2W4DEV6ULAHMX27LH56", "QL26Z5KZ4YRRG2BXXGDRRLV357", "677TWRAJ5NSNHCE243POQPEG7K",
    "66MEBQJLGAGVXDX3KZ2YFTTVJM", "6D4VUWAQD6R65ICSDLFAATC67V", "7GXLD5CNU3TDUQSSW42SHL7B5D",
    "RQETUMEBG2ZM2NF2EZAQHGHWWE", "DCRX5ANWDMXZFIDVAXYLQZYMRN", "5SDWT7YAF7L4WWANAGYINZAYXH",
    "PZILRV7I2S6WKUSHKYRLA2JQY3", "2G66TK2PZ5MOTAZDN7BFS3LAIH", "QOLJ3WGJ6JS3FMMXBNTNAIKXVK",
    "FMAL67YTHDCCYVZ5CRMN2XJPDN", "UOTZDXTJKQ3YAIRKHTYNX6G55P", "X3DLNPJ3V62LRHGEY4DTT35H3R",
    "DKU7CHNXPB5QRZVGIQZW46XCKC", "RAKBD4LQKEDTVDSK3DVTRWG23B", "INTRA7BWHLVQMBRKBJNUSMF7MU",
    "AUYRBNVCOYYHOHUYOOFIZ2FWMD", "22EJVDEQ7PASLBAMTVKXOQP5RJ", "3S6NATWA57SFTZEW7UZUOUYAEU"
]

let benchmark_messages_mldsa87 = [
    "LQQPGPNUME6QDNDTQTS4BA7I7M", "PTYEEJ7RMI6MXNN6PZH222Y6QI", "R6DTHAADKNMEADDK5ECPNOTOAT",
    "S2QM7VDC6UKRQNRETZMNAZ6SJT", "EYULPTSJORQJCNYNYVHDFN4N3F", "YETZNHZ75SXFU672VQ5WXYEPV2",
    "KTSND3JGA4AN3PCMG4455JEXGR", "JGE6HK37O6XMWZQZCHFUPNUEXP", "CRYB2FZD2BYNANBFFO2HRZEHGZ",
    "7MLNDZJ7OIEPBJZOMULOMQH2BA", "4WQCNTIFVSX2DNALMWUKZRA6CI", "Y5NK4OBDSDWC5WLL27CEEXYYOT",
    "C4SSWSPBVCDAWJXH2CDMXR36LH", "THDBKXRTKWJUGJMAAYTWTFMX7Z", "NWXPUD4DAA6QOREW4AFFYQYQNG",
    "3RQIJXMO7WYHBEBL3G6EOLNZNQ", "R7JEOHFP2C7O4AVPRPRELXWOMM", "LU6MWR7SZXVIKS54BY62X67NPA",
    "FG2FFM4F2ECKHCSJ75KXK632JP", "BF76ZDSVVUSYS5KK4FFD22YPS7", "HCLBWZRLHEMYZLFWHLAN2BKCZ7",
    "HGFVS4QC7AWXYPVRSWAK77KTQF", "LUZ3C53PUUHBWCDJ7WAHK2UT3K", "Y3WR6SMDUBW34N3MUT7EQYIJCV",
    "F2X35AQTXVZBMPXTWNAAH4ZX2W", "6MKFFDYWD6ZAKS3C6GRCRLZLRF", "AFMZYYFRHKMQRNKU5UTSKQ74H6",
    "TDTN7J3O367OVPWLESRNPLN4M2", "WYMLD2X6N4CZ2RDOKF5CFTSYTG", "UNPTSBLJ6HZRNR72T2VEEHCFX2",
    "SNCM4R2P27AJOXBS67RMCARS3U", "OU7QBE5QOXO7CIYTBJR3KOW2WK", "2NNQOBQKZ2OD4ZAXI3SNEURYUP",
    "YQTUPOYBT67XPCHIGKSGSKC3BZ", "HGB4ZM3G76IXYWWCMVT3HONRIS", "WZC6QUKRZZ2TOVA277JYKQITEW",
    "XO2WT46A5HYL6CUJF7SGJ6YWOG", "4QJA35PMYQIDRZ7ZHG7RLZJVGF", "BMJZELWZ4I2UWXESU3NR6ATC4M",
    "XWLFB7FN6D5PRY6YUXC5JUIBFM", "WRAFFF27AVTIOYIBYA2IPTXI3R", "VOXUTYTN2XZ362OJFO2R53UCUF",
    "UHN73ARJ737WUJ6QYEI7U46OPO", "3Y3K5E2A4ML3VYVNAFWEEIXTSN", "QMU4322NKPRLE7JBGYFGS36H2S",
    "NJAQTNCXPVDICTDVUKTPRCD2AX", "OC373ZFBNV2H46T6OY3XRPSUHG", "UBLAS6CDWE3A662MLKP7QDEOCC",
    "BKFDLAL2RTPMERYVW3B7UJ5W3H", "QFKFGXKGW5SAKLBAWQXUWW77OS", "EJNUQHTLLOVB4ARETOGLY4WUTJ",
    "N243OCMVLLAO6I2XLCYOIMQYGY", "YRRFLWK7ZASUKYX7ZLQMW2PJ6X", "3DGVPBWD2BIK6KQE65K72DNJNM",
    "TJRYMNOAIW33VIHKLJG4GXAVUK", "6DSRINAYXL34U54U355U7IVFGS", "6CHA4MX7LVS77XKRWG7IYC3XVL",
    "GM2CEGBEPBOHAPIOBUWJ4MJNTG", "VJKHGBY33VUIJFEQLX3JVUNQBD", "DTOHAD5M2KL46IZHE4TPLJWHTI",
    "IYFG3UDN7ROOY2ZFSLM2BU2LMQ", "A5OGJHPOE4PW6QSZYHZ5TKPGIC", "FX4BCN67AEGCLUTLFPNDL3SQU5",
    "MWIZQVOZOHTTBUXC3BEX62MNI5", "BYHVJHBLK4O6LFSKEIQ3CAAKU7", "QJU7P6KWSSKAA5GVA6RH4OV7MX",
    "I3T3XM5Z5TAJHAYDQHFA2ZV7PU", "L46MQCHV3TJ6FYIQQ2FCJXES74", "QXZRQIYAJMXYR6PU3VDYGCIT5W",
    "MFS53RR2XEYS22NYOJLGTHVTTM", "FRWIWJRP4AQMXWX4WJ4WYVKM3E", "X6GK6IGVLJWYSHLKHGXSW3TJDP",
    "L5LPJ2HIWA4UY6G6FMZXGDEDAM", "GD6FYOYUGDHXEQ5S2KLJEGNSN7", "ODAL7ZRKXSPAAN5DVRBWJQCFQX",
    "CV3QFBDXBPT3SCPJGUYSMDN6ZS", "IGSLSACRZ6XID466KQIB4YNGYO", "WZ2EACBN26RAML2S52YXRYP2OF",
    "LB76VEVNOBYFMKFZ7SDFCBCHQE", "TLFA7EU3JJFAP6EMUKNV2ZXRBM", "SIIJF6OXAKRP25CBUYFBRCDDVP",
    "TEPNI7TJ7HASJWIQMBS4VFLRQC", "VK2JINYWEDV7IQFWH4OTAD4W5O", "GILUH5AMVE4TM7EKPXJBZGT6EJ",
    "DV7ALFRAW3TI4WMQQLDTO6RNHN", "CAIB5G3NXC5ASPLFIWAFPVHS5B", "MLFJXZUOAGN7EGPMXOOVTB2CL4",
    "6MZYT3ANWHBOS67WGHZI3QPEAP", "LVJDQB52C2PERSSQJRMRCJ4UBF", "QY4VKAZAYQIZOX2L2VO2QHAQVC",
    "UAA5SST2XA76JPKM3XOZ5RUHFI", "VLZWF53JSQ6SCRUFDKVPXWAS4L", "NX2DZIKMJIYXUNSAHFP23FHTBU",
    "F5OAKDDDA34A2RPIKDPM5CYPMZ", "E5PEP3ANIK2L4VLOST4NIYNKBD", "IPBGFLHSMP4UFXF6XJX42T6CAL",
    "XHPU7DBFTZB2TX5K34AD6DJTK3", "2ZU7EJN2DG2UMT6HX5KGS2RFT6", "SD5S7U34WSE4GBPKVDUDZLBIEH",
    "WZFFL3BTQAV4VQMSAGCS45SGG3", "QE7ZT2LI4CA5DLSVMHV6CP3E3V", "YIWMS6AS72Z5N2ALZNFGCYC5QL",
    "A4QJ5FNY54THAKBOB65K2JBIV7", "6LORQGA3QO7TNADHEIINQZEE26", "5V45M6RAKOZDMONYY4DIH3ZBL2",
    "SVP7UYIZ5RTLWRKFLCWHAQV3Y2", "C2UYQL2BBE4VLUJ3IFNFMHAN7O", "P4DS44LGP2ERZB3OB7JISQKBXA",
    "A6B4O5MWALOEHLILSVDOIXHQ4Z", "DKQJTW5QF7KDZA3IR4X5R5F3CG", "H6QFQX2C2QTH3YKEOO57SQS23J",
    "DIF373ML2RWZMEOIVUHFXKUG7O", "Z5PPIA3GJ74QXFFCOSUAQMN5YN", "PM6XIDECSS5S77UXMB55VZHZSE"
]
