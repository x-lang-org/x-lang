// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build fips140v1.0

// Translated from go1.27.5 src/crypto/mldsa/mldsa_fips140v1.0_test.go
module mldsa_test

import crypto
import crypto.mldsa as .
import testing

export function test_unavailable(mutable t: &testing::T) {
    for params in [mldsa44(), mldsa65(), mldsa87()] {
        t.run(params.string(), function(mutable t: &testing::T) {
            {
                let (_, err) = generate_key(params)
                if err == nil {
                    t.common.errorf("GenerateKey: want error, got nil")
                }
            }
            {
                let (_, err) = new_private_key(params, ([byte])::with_length(PRIVATE_KEY_SIZE))
                if err == nil {
                    t.common.errorf("NewPrivateKey: want error, got nil")
                }
            }
            {
                let (_, err) = new_public_key(params, ([byte])::with_length(params.public_key_size()))
                if err == nil {
                    t.common.errorf("NewPublicKey: want error, got nil")
                }
            }
            {
                let err = verify(&PublicKey {}, nil, nil, nil)
                if err == nil {
                    t.common.errorf("Verify: want error, got nil")
                }
            }
        })
    }
}

export function test_methods_panic(mutable t: &testing::T) {
    let mutable sk = &PrivateKey {}
    let mutable pk = &PublicKey {}
    let cases: [struct { name: string, fn: () -> unit }] = [struct { name: string, fn: () -> unit } { name: "PrivateKey.Public", fn: function() {
        sk.public()
    } }, struct { name: string, fn: () -> unit } { name: "PrivateKey.Equal", fn: function() {
        sk.equal(sk)
    } }, struct { name: string, fn: () -> unit } { name: "PrivateKey.PublicKey", fn: function() {
        sk.public_key()
    } }, struct { name: string, fn: () -> unit } { name: "PrivateKey.Bytes", fn: function() {
        sk.bytes()
    } }, struct { name: string, fn: () -> unit } { name: "PrivateKey.Sign", fn: function() {
        sk.sign(nil, nil, nil)
    } }, struct { name: string, fn: () -> unit } { name: "PrivateKey.SignDeterministic", fn: function() {
        sk.sign_deterministic(nil, nil)
    } }, struct { name: string, fn: () -> unit } { name: "PublicKey.Bytes", fn: function() {
        pk.bytes()
    } }, struct { name: string, fn: () -> unit } { name: "PublicKey.Equal", fn: function() {
        pk.equal(pk)
    } }, struct { name: string, fn: () -> unit } { name: "PublicKey.Parameters", fn: function() {
        pk.parameters()
    } }]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            defer function() {
                {
                    let r = recover()
                    if r == nil {
                        t.common.errorf("%s: did not panic", tc.name)
                    }
                }
            }()
            tc.fn()
        })
    }
}

export function test_parameters_available(mutable t: &testing::T) {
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
        {
            let got = tc.params.string()
            if got != tc.name {
                t.common.errorf("String() = %q, want %q", got, tc.name)
            }
        }
        {
            let got = tc.params.public_key_size()
            if got != tc.pk_size {
                t.common.errorf("%s PublicKeySize() = %d, want %d", tc.name, got, tc.pk_size)
            }
        }
        {
            let got = tc.params.signature_size()
            if got != tc.sig_size {
                t.common.errorf("%s SignatureSize() = %d, want %d", tc.name, got, tc.sig_size)
            }
        }
    }
}
