// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/auth_test.go
module tls

import crypto
import crypto.fips140
import crypto.internal.cryptotest
import crypto.mldsa
import crypto.tls.internal.fips140tls
import internal.testenv
import strconv
import testing

export function test_signature_selection(mutable t: &testing::T) {
    let mutable pkcs1_cert = test_rsa2048_cert
    pkcs1_cert.supported_signature_algorithms = [PKCS1_WITH_SHA1, PKCS1_WITH_SHA256]
    let tests: [struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: uint8, expected_hash: crypto::Hash }] = [struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: [PKCS1_WITH_SHA1, PKCS1_WITH_SHA256],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: PKCS1_WITH_SHA256,
        expected_sig_type: SIGNATURE_PKCS1V15,
        expected_hash: crypto::SHA256,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: [PKCS1_WITH_SHA1, PKCS1_WITH_SHA256],
        tls_version: VERSION_TLS12,
        godebug: "tlssha1=1",
        expected_sig_alg: PKCS1_WITH_SHA1,
        expected_sig_type: SIGNATURE_PKCS1V15,
        expected_hash: crypto::SHA1,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: [PKCS1_WITH_SHA512, PKCS1_WITH_SHA1],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: PKCS1_WITH_SHA512,
        expected_sig_type: SIGNATURE_PKCS1V15,
        expected_hash: crypto::SHA512,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: [PSS_WITH_SHA256, PKCS1_WITH_SHA256],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: PSS_WITH_SHA256,
        expected_sig_type: SIGNATURE_RSAPSS,
        expected_hash: crypto::SHA256,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: pkcs1_cert,
        peer_sig_algs: [PSS_WITH_SHA256, PKCS1_WITH_SHA256],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: PKCS1_WITH_SHA256,
        expected_sig_type: SIGNATURE_PKCS1V15,
        expected_hash: crypto::SHA256,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: [PSS_WITH_SHA384, PKCS1_WITH_SHA1],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: PSS_WITH_SHA384,
        expected_sig_type: SIGNATURE_RSAPSS,
        expected_hash: crypto::SHA384,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: [PKCS1_WITH_SHA1, PSS_WITH_SHA384],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: PSS_WITH_SHA384,
        expected_sig_type: SIGNATURE_RSAPSS,
        expected_hash: crypto::SHA384,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ecdsap256_cert,
        peer_sig_algs: [ECDSA_WITH_SHA1, ECDSA_WITH_P256_AND_SHA256],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: ECDSA_WITH_P256_AND_SHA256,
        expected_sig_type: SIGNATURE_ECDSA,
        expected_hash: crypto::SHA256,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ecdsap256_cert,
        peer_sig_algs: [ECDSA_WITH_SHA1],
        tls_version: VERSION_TLS12,
        godebug: "tlssha1=1",
        expected_sig_alg: ECDSA_WITH_SHA1,
        expected_sig_type: SIGNATURE_ECDSA,
        expected_hash: crypto::SHA1,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ecdsap256_cert,
        peer_sig_algs: [ECDSA_WITH_P256_AND_SHA256],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: ECDSA_WITH_P256_AND_SHA256,
        expected_sig_type: SIGNATURE_ECDSA,
        expected_hash: crypto::SHA256,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ecdsap256_cert,
        peer_sig_algs: [ECDSA_WITH_P256_AND_SHA256],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: ECDSA_WITH_P256_AND_SHA256,
        expected_sig_type: SIGNATURE_ECDSA,
        expected_hash: crypto::SHA256,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ed25519_cert,
        peer_sig_algs: [ED25519],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: ED25519,
        expected_sig_type: SIGNATURE_ED25519,
        expected_hash: direct_signing,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ed25519_cert,
        peer_sig_algs: [ED25519],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: ED25519,
        expected_sig_type: SIGNATURE_ED25519,
        expected_hash: direct_signing,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_mldsa44_cert,
        peer_sig_algs: [MLDSA44],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: MLDSA44,
        expected_sig_type: SIGNATURE_MLDSA,
        expected_hash: direct_signing,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_mldsa65_cert,
        peer_sig_algs: [MLDSA65],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: MLDSA65,
        expected_sig_type: SIGNATURE_MLDSA,
        expected_hash: direct_signing,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_mldsa87_cert,
        peer_sig_algs: [MLDSA87],
        tls_version: VERSION_TLS13,
        godebug: "",
        expected_sig_alg: MLDSA87,
        expected_sig_type: SIGNATURE_MLDSA,
        expected_hash: direct_signing,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_rsa2048_cert,
        peer_sig_algs: nil,
        tls_version: VERSION_TLS12,
        godebug: "tlssha1=1",
        expected_sig_alg: PKCS1_WITH_SHA1,
        expected_sig_type: SIGNATURE_PKCS1V15,
        expected_hash: crypto::SHA1,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ecdsap256_cert,
        peer_sig_algs: nil,
        tls_version: VERSION_TLS12,
        godebug: "tlssha1=1",
        expected_sig_alg: ECDSA_WITH_SHA1,
        expected_sig_type: SIGNATURE_ECDSA,
        expected_hash: crypto::SHA1,
    }, struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16, godebug: string, expected_sig_alg: SignatureScheme, expected_sig_type: byte, expected_hash: crypto::Hash } {
        cert: test_ecdsap256_cert,
        peer_sig_algs: [ECDSA_WITH_P384_AND_SHA384],
        tls_version: VERSION_TLS12,
        godebug: "",
        expected_sig_alg: ECDSA_WITH_P384_AND_SHA384,
        expected_sig_type: SIGNATURE_ECDSA,
        expected_hash: crypto::SHA384,
    }]
    for (test_no, test) in tests {
        t.run(strconv::itoa(test_no), function(mutable t: &testing::T) {
            if fips140tls::required() and test.expected_hash == crypto::SHA1 {
                t.common.skip("skipping test not compatible with TLS FIPS mode")
            }
            when test.expected_sig_alg is {
                MLDSA44 | MLDSA65 | MLDSA87 => {
                    cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
                }
            }
            if test.godebug != "" {
                testenv::set_godebug(t, test.godebug)
            } else {
                t.parallel()
            }
            let (sig_alg, mutable err) = select_signature_scheme(test.tls_version, &test.cert, test.peer_sig_algs)
            if err != nil {
                t.common.errorf("unexpected selectSignatureScheme error: %v", err)
            }
            if test.expected_sig_alg != sig_alg {
                t.common.errorf("expected signature scheme %v, got %v", test.expected_sig_alg, sig_alg)
            }
            let mutable sig_type: byte = 0
            let mutable hash_func: crypto::Hash = 0
            (sig_type, hash_func, err) = type_and_hash_from_signature_scheme(sig_alg)
            if err != nil {
                t.common.errorf("unexpected typeAndHashFromSignatureScheme error: %v", err)
            }
            if test.expected_sig_type != sig_type {
                t.common.errorf("expected signature algorithm %#x, got %#x", test.expected_sig_type, sig_type)
            }
            if test.expected_hash != hash_func {
                t.common.errorf("expected hash function %#x, got %#x", test.expected_hash, hash_func)
            }
        })
    }
    let mutable broken_cert = test_rsa2048_cert
    broken_cert.supported_signature_algorithms = [ED25519]
    let bad_tests: [struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 }] = [
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: [ECDSA_WITH_P256_AND_SHA256, ECDSA_WITH_SHA1], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: [PKCS1_WITH_SHA256, PKCS1_WITH_SHA1], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: [0], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ed25519_cert, peer_sig_algs: [ECDSA_WITH_P256_AND_SHA256, ECDSA_WITH_SHA1], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: [ED25519], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: broken_cert, peer_sig_algs: [ED25519], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: broken_cert, peer_sig_algs: [PKCS1_WITH_SHA256], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ed25519_cert, peer_sig_algs: nil, tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: nil, tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: nil, tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ed25519_cert, peer_sig_algs: nil, tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: [ECDSA_WITH_P384_AND_SHA384], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: [PKCS1_WITH_SHA256], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: pkcs1_cert, peer_sig_algs: [PSS_WITH_SHA256, PKCS1_WITH_SHA256], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: [ECDSA_WITH_SHA1], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa1024_cert, peer_sig_algs: [PSS_WITH_SHA512], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: [PKCS1_WITH_SHA1], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: [ECDSA_WITH_SHA1], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: nil, tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: nil, tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa44_cert, peer_sig_algs: [MLDSA44], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa65_cert, peer_sig_algs: [MLDSA65], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa87_cert, peer_sig_algs: [MLDSA87], tls_version: VERSION_TLS12 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa44_cert, peer_sig_algs: [MLDSA65], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa65_cert, peer_sig_algs: [MLDSA87], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa87_cert, peer_sig_algs: [MLDSA44], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_mldsa44_cert, peer_sig_algs: [ED25519], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_rsa2048_cert, peer_sig_algs: [MLDSA44], tls_version: VERSION_TLS13 },
        struct { cert: Certificate, peer_sig_algs: [SignatureScheme], tls_version: uint16 } { cert: test_ecdsap256_cert, peer_sig_algs: [MLDSA44], tls_version: VERSION_TLS13 }
    ]
    for (test_no, test) in bad_tests {
        let (sig_alg, err) = select_signature_scheme(test.tls_version, &test.cert, test.peer_sig_algs)
        if err == nil {
            t.common.errorf("test[%d]: unexpected success, got %v", test_no, sig_alg)
        }
    }
}

export function test_legacy_type_and_hash(mutable t: &testing::T) {
    let (mutable sig_type, mutable hash_func, mutable err) = legacy_type_and_hash_from_public_key(test_rsa2048_key.public())
    if err != nil {
        t.common.errorf("RSA: unexpected error: %v", err)
    }
    {
        let expected_sig_type = SIGNATURE_PKCS1V15
        if expected_sig_type != sig_type {
            t.common.errorf("RSA: expected signature type %#x, got %#x", expected_sig_type, sig_type)
        }
    }
    {
        let expected_hash_func = crypto::MD5_SHA1
        if expected_hash_func != hash_func {
            t.common.errorf("RSA: expected hash %#x, got %#x", expected_hash_func, hash_func)
        }
    }
    (sig_type, hash_func, err) = legacy_type_and_hash_from_public_key(test_ecdsap256_key.public())
    if err != nil {
        t.common.errorf("ECDSA: unexpected error: %v", err)
    }
    {
        let expected_sig_type = SIGNATURE_ECDSA
        if expected_sig_type != sig_type {
            t.common.errorf("ECDSA: expected signature type %#x, got %#x", expected_sig_type, sig_type)
        }
    }
    {
        let expected_hash_func = crypto::SHA1
        if expected_hash_func != hash_func {
            t.common.errorf("ECDSA: expected hash %#x, got %#x", expected_hash_func, hash_func)
        }
    }
    (_, _, err) = legacy_type_and_hash_from_public_key(test_ed25519_key.public())
    if err == nil {
        t.common.errorf("Ed25519: unexpected success")
    }
    if fips140::version() != "v1.0.0" {
        for key in [test_mldsa44_key, test_mldsa65_key, test_mldsa87_key] {
            {
                let (_, _, err) = legacy_type_and_hash_from_public_key(key.public_key())
                if err == nil {
                    t.common.errorf("%s: unexpected success", key.public_key().parameters())
                }
            }
        }
    }
}

// test_supported_signature_algorithms checks that all supportedSignatureAlgorithms
// have valid type and hash information.
export function test_supported_signature_algorithms(mutable t: &testing::T) {
    for sig_alg in supported_signature_algorithms(VERSION_TLS12, VERSION_TLS13) {
        let (sig_type, hash, err) = type_and_hash_from_signature_scheme(sig_alg)
        if err != nil {
            t.common.errorf("%v: unexpected error: %v", sig_alg, err)
        }
        if sig_type == 0 {
            t.common.errorf("%v: missing signature type", sig_alg)
        }
        if hash == 0 and sig_alg != ED25519 and sig_alg != MLDSA44 and sig_alg != MLDSA65 and sig_alg != MLDSA87 {
            t.common.errorf("%v: missing hash", sig_alg)
        }
    }
}
