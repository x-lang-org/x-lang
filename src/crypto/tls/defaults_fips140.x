// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !boringcrypto

// Translated from go1.27.5 src/crypto/tls/defaults_fips140.go
module tls

import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.internal.boring
import crypto.mldsa
import crypto.rsa
import crypto.x509

let allowed_supported_versions_fips: [uint16] = [VERSION_TLS12, VERSION_TLS13]

let allowed_curve_preferences_fips: [CurveID] = [
    X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, MLKEM1024, CURVE_P256,
    CURVE_P384, CURVE_P521
]

let allowed_signature_algorithms_fips: [SignatureScheme] = [
    PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256, ED25519, MLDSA44, MLDSA65, MLDSA87,
    PSS_WITH_SHA384, PSS_WITH_SHA512, PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512,
    ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512
]

let allowed_cipher_suites_fips: [uint16] = [
    TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
    TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256, TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256
]

let allowed_cipher_suites_tls13_fips: [uint16] = [TLS_AES_128_GCM_SHA256, TLS_AES_256_GCM_SHA384]

function is_certificate_allowed_fips(c: &x509::Certificate) -> boolean {
    when c.public_key is {
        &rsa::PublicKey as k => {
            return k.n.bit_len() >= 2048
        }
        &ecdsa::PublicKey as k => {
            return k.curve == elliptic::p256() or k.curve == elliptic::p384() or k.curve == elliptic::p521()
        }
        ed25519::PublicKey => {
            return true
        }
        &mldsa::PublicKey => {
            return not boring::ENABLED
        }
        _ => {
            return false
        }
    }
}
