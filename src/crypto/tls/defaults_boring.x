// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/crypto/tls/defaults_boring.go
module tls

import crypto.ecdsa
import crypto.elliptic
import crypto.rsa
import crypto.x509

let allowed_supported_versions_fips: [uint16] = [version_tls12, version_tls13]

let allowed_curve_preferences_fips: [CurveID] = [curve_p256, curve_p384, curve_p521]

let allowed_signature_algorithms_fips: [SignatureScheme] = [
    pss_with_sha256, pss_with_sha384, pss_with_sha512, pkcs1_with_sha256,
    ecdsa_with_p256_and_sha256, pkcs1_with_sha384, ecdsa_with_p384_and_sha384,
    pkcs1_with_sha512, ecdsa_with_p521_and_sha512
]

let allowed_cipher_suites_fips: [uint16] = [tls_ecdhe_rsa_with_aes_128_gcm_sha256, tls_ecdhe_rsa_with_aes_256_gcm_sha384, tls_ecdhe_ecdsa_with_aes_128_gcm_sha256, tls_ecdhe_ecdsa_with_aes_256_gcm_sha384]

let allowed_cipher_suites_tls13_fips: [uint16] = [tls_aes_128_gcm_sha256, tls_aes_256_gcm_sha384]

function is_certificate_allowed_fips(c: &x509::Certificate) -> boolean {
    when c.public_key is {
        &rsa::PublicKey as k => {
            let size = k.n.bit_len()
            return size == 2048 or size == 3072 or size == 4096
        }
        &ecdsa::PublicKey as k => {
            return k.curve == elliptic::p256() or k.curve == elliptic::p384() or k.curve == elliptic::p521()
        }
    }
    return false
}
