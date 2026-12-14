// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/defaults.go
module tls

import internal.godebug
import slices
import unsafe as _

// tlsmlkem=0 restores the pre-Go 1.24 default key exchanges.
let mutable tlsmlkem = godebug::new("tlsmlkem")

// With tlsdemote256ecc=0, X25519 and P-256 precede P-384 and P-521, and
// the default client sends an initial X25519 key share.
let mutable tlsdemote256ecc = godebug::new("tlsdemote256ecc")

// tlssecpmlkem=0 restores the pre-Go 1.26 default key exchanges.
let mutable tlssecpmlkem = godebug::new("tlssecpmlkem")

//go:linkname default_curve_enabled crypto/tls.defaultCurveEnabled
// default_curve_enabled returns whether the key exchange c is enabled by default.
function default_curve_enabled(c: CurveID) -> boolean {
    when c is {
        X25519 | CURVE_P256 | CURVE_P384 | CURVE_P521 => {
            return true
        }
        X25519_MLKEM768 => {
            return tlsmlkem.value() != "0"
        }
        SEC_P256R1_MLKEM768 | SEC_P384R1_MLKEM1024 => {
            return tlsmlkem.value() != "0" and tlssecpmlkem.value() != "0"
        }
        _ => {
            return false
        }
    }
}

//go:linkname curve_preference_order crypto/tls.curvePreferenceOrder
// curve_preference_order is the preference order of key exchanges. It must
// include every supported key exchange.
function curve_preference_order() -> [CurveID] {
    let mutable classical: [CurveID] = [CURVE_P384, CURVE_P521, X25519, CURVE_P256]
    if tlsdemote256ecc.value() == "0" {
        classical = [X25519, CURVE_P256, CURVE_P384, CURVE_P521]
    }
    return slices::concat([X25519_MLKEM768, SEC_P256R1_MLKEM768, SEC_P384R1_MLKEM1024, MLKEM1024], classical)
}

//go:linkname default_supported_signature_algorithms crypto/tls.defaultSupportedSignatureAlgorithms
// default_supported_signature_algorithms returns the signature and hash algorithms that
// the code advertises and supports in a TLS 1.2+ ClientHello and in a TLS 1.2+
// CertificateRequest. The two fields are merged to match with TLS 1.3.
// Note that in TLS 1.2, the ECDSA algorithms are not constrained to P-256, etc.
function default_supported_signature_algorithms() -> [SignatureScheme] {
    return [
        MLDSA44, MLDSA65, MLDSA87, PSS_WITH_SHA256, ECDSA_WITH_P256_AND_SHA256, ED25519,
        PSS_WITH_SHA384, PSS_WITH_SHA512, PKCS1_WITH_SHA256, PKCS1_WITH_SHA384, PKCS1_WITH_SHA512,
        ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512, PKCS1_WITH_SHA1, ECDSA_WITH_SHA1
    ]
}

//go:linkname supported_cipher_suites crypto/tls.supportedCipherSuites
function supported_cipher_suites(aes_gcm_preferred: boolean) -> [uint16] {
    if aes_gcm_preferred {
        return slices::clone(cipher_suites_preference_order)
    } else {
        return slices::clone(cipher_suites_preference_order_no_aes)
    }
}

//go:linkname default_cipher_suites crypto/tls.defaultCipherSuites
function default_cipher_suites(aes_gcm_preferred: boolean) -> [uint16] {
    let cipher_suites = supported_cipher_suites(aes_gcm_preferred)
    return slices::delete_func(cipher_suites, function(c: uint16) -> boolean {
        return disabled_cipher_suites[c]
    })
}

// default_cipher_suites_tls13 is also the preference order, since there are no
// disabled by default TLS 1.3 cipher suites. The same AES vs ChaCha20 logic as
// cipherSuitesPreferenceOrder applies.
// defaultCipherSuitesTLS13 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/quic-go/quic-go
// - github.com/sagernet/quic-go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname default_cipher_suites_tls13 crypto/tls.defaultCipherSuitesTLS13
let default_cipher_suites_tls13: [uint16] = [TLS_AES_128_GCM_SHA256, TLS_AES_256_GCM_SHA384, TLS_CHACHA20_POLY1305_SHA256]

// default_cipher_suites_tls13_no_aes should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/quic-go/quic-go
// - github.com/sagernet/quic-go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname default_cipher_suites_tls13_no_aes crypto/tls.defaultCipherSuitesTLS13NoAES
let default_cipher_suites_tls13_no_aes: [uint16] = [TLS_CHACHA20_POLY1305_SHA256, TLS_AES_128_GCM_SHA256, TLS_AES_256_GCM_SHA384]
