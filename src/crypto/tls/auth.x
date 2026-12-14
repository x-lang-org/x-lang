// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/auth.go
module tls

import bytes
import crypto
import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.mldsa
import crypto.rsa
import errors
import fmt
import hash
import io
import slices

// verify_handshake_signature verifies a signature against unhashed handshake contents.
function verify_handshake_signature(sig_type: uint8, pubkey: crypto::PublicKey, hash_func: crypto::Hash, mutable signed: [byte], sig: [byte]) -> Error {
    if hash_func != direct_signing {
        if not hash_func.available() {
            return fmt::errorf("hash function unavailable: %v", hash_func)
        }
        let h = hash_func.new()
        h.write(signed)
        signed = h.sum(nil)
    }
    when sig_type is {
        SIGNATURE_ECDSA => {
            let (pub_key, ok) = try_as<&ecdsa::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an ECDSA public key, got %T", pubkey)
            }
            if not ecdsa::verify_asn1(pub_key, signed, sig) {
                return errors::new("ECDSA verification failure")
            }
        }
        SIGNATURE_ED25519 => {
            let (pub_key, ok) = try_as<ed25519::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an Ed25519 public key, got %T", pubkey)
            }
            if not ed25519::verify(pub_key, signed, sig) {
                return errors::new("Ed25519 verification failure")
            }
        }
        SIGNATURE_MLDSA => {
            let (pub_key, ok) = try_as<&mldsa::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an ML-DSA public key, got %T", pubkey)
            }
            {
                let err = mldsa::verify(pub_key, signed, sig, nil)
                if err != nil {
                    return fmt::errorf("ML-DSA verification failure: %w", err)
                }
            }
        }
        SIGNATURE_PKCS1V15 => {
            let (pub_key, ok) = try_as<&rsa::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an RSA public key, got %T", pubkey)
            }
            {
                let err = rsa::verify_pkcs1v15(pub_key, hash_func, signed, sig)
                if err != nil {
                    return err
                }
            }
        }
        SIGNATURE_RSAPSS => {
            let (pub_key, ok) = try_as<&rsa::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an RSA public key, got %T", pubkey)
            }
            let sign_opts = &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH }
            {
                let err = rsa::verify_pss(pub_key, hash_func, signed, sig, sign_opts)
                if err != nil {
                    return err
                }
            }
        }
        _ => {
            return errors::new("internal error: unknown signature type")
        }
    }
    return nil
}

// verify_legacy_handshake_signature verifies a TLS 1.0 and 1.1 signature against
// pre-hashed handshake contents.
function verify_legacy_handshake_signature(sig_type: uint8, pubkey: crypto::PublicKey, hash_func: crypto::Hash, hashed: [byte], sig: [byte]) -> Error {
    when sig_type is {
        SIGNATURE_ECDSA => {
            let (pub_key, ok) = try_as<&ecdsa::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an ECDSA public key, got %T", pubkey)
            }
            if not ecdsa::verify_asn1(pub_key, hashed, sig) {
                return errors::new("ECDSA verification failure")
            }
        }
        SIGNATURE_PKCS1V15 => {
            let (pub_key, ok) = try_as<&rsa::PublicKey>(pubkey)
            if not ok {
                return fmt::errorf("expected an RSA public key, got %T", pubkey)
            }
            {
                let err = rsa::verify_pkcs1v15(pub_key, hash_func, hashed, sig)
                if err != nil {
                    return err
                }
            }
        }
        _ => {
            return errors::new("internal error: unknown signature type")
        }
    }
    return nil
}

const SERVER_SIGNATURE_CONTEXT = "TLS 1.3, server CertificateVerify\x00"

const CLIENT_SIGNATURE_CONTEXT = "TLS 1.3, client CertificateVerify\x00"

let signature_padding: [byte] = [
    0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
    0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
    0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
    0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20,
    0x20, 0x20, 0x20, 0x20
]

// signed_message returns the (unhashed) message to be signed by certificate keys
// in TLS 1.3. See RFC 8446, Section 4.4.3.
function signed_message(context: string, transcript: hash::Hash) -> [byte] {
    const MAX_SIZE = 64 + SERVER_SIGNATURE_CONTEXT.length() + 512 / 8
    let mutable b = bytes::new_buffer(([byte])::with_capacity(MAX_SIZE))
    b.write(signature_padding)
    io::write_string(b, context)
    b.write(transcript.sum(nil))
    return b.bytes()
}

// type_and_hash_from_signature_scheme returns the corresponding signature type and
// crypto.Hash for a given TLS SignatureScheme.
function type_and_hash_from_signature_scheme(signature_algorithm: SignatureScheme) -> (uint8, crypto::Hash, Error) {
    let mutable sig_type: uint8 = 0
    let mutable hash: crypto::Hash = 0
    when signature_algorithm is {
        PKCS1_WITH_SHA1 | PKCS1_WITH_SHA256 | PKCS1_WITH_SHA384 | PKCS1_WITH_SHA512 => {
            sig_type = SIGNATURE_PKCS1V15
        }
        PSS_WITH_SHA256 | PSS_WITH_SHA384 | PSS_WITH_SHA512 => {
            sig_type = SIGNATURE_RSAPSS
        }
        ECDSA_WITH_SHA1 | ECDSA_WITH_P256_AND_SHA256 | ECDSA_WITH_P384_AND_SHA384 | ECDSA_WITH_P521_AND_SHA512 => {
            sig_type = SIGNATURE_ECDSA
        }
        ED25519 => {
            sig_type = SIGNATURE_ED25519
        }
        MLDSA44 | MLDSA65 | MLDSA87 => {
            sig_type = SIGNATURE_MLDSA
        }
        _ => {
            return (0, 0, fmt::errorf("unsupported signature algorithm: %v", signature_algorithm))
        }
    }
    when signature_algorithm is {
        PKCS1_WITH_SHA1 | ECDSA_WITH_SHA1 => {
            hash = crypto::SHA1
        }
        PKCS1_WITH_SHA256 | PSS_WITH_SHA256 | ECDSA_WITH_P256_AND_SHA256 => {
            hash = crypto::SHA256
        }
        PKCS1_WITH_SHA384 | PSS_WITH_SHA384 | ECDSA_WITH_P384_AND_SHA384 => {
            hash = crypto::SHA384
        }
        PKCS1_WITH_SHA512 | PSS_WITH_SHA512 | ECDSA_WITH_P521_AND_SHA512 => {
            hash = crypto::SHA512
        }
        ED25519 => {
            hash = direct_signing
        }
        MLDSA44 | MLDSA65 | MLDSA87 => {
            hash = direct_signing
        }
        _ => {
            return (0, 0, fmt::errorf("unsupported signature algorithm: %v", signature_algorithm))
        }
    }
    return (sig_type, hash, nil)
}

// legacy_type_and_hash_from_public_key returns the fixed signature type and crypto.Hash for
// a given public key used with TLS 1.0 and 1.1, before the introduction of
// signature algorithm negotiation.
function legacy_type_and_hash_from_public_key(pub: crypto::PublicKey) -> (uint8, crypto::Hash, Error) {
    when pub is {
        &rsa::PublicKey => {
            return (SIGNATURE_PKCS1V15, crypto::MD5_SHA1, nil)
        }
        &ecdsa::PublicKey => {
            return (SIGNATURE_ECDSA, crypto::SHA1, nil)
        }
        ed25519::PublicKey => {
            return (0, 0, fmt::errorf("tls: Ed25519 public keys are not supported before TLS 1.2"))
        }
        &mldsa::PublicKey => {
            return (0, 0, fmt::errorf("tls: ML-DSA public keys are not supported before TLS 1.3"))
        }
        _ => {
            return (0, 0, fmt::errorf("tls: unsupported public key: %T", pub))
        }
    }
}

let rsa_signature_schemes: [struct { scheme: SignatureScheme, min_modulus_bytes: integer }] = [
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PSS_WITH_SHA256, min_modulus_bytes: crypto::SHA256.size() * 2 + 2 },
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PSS_WITH_SHA384, min_modulus_bytes: crypto::SHA384.size() * 2 + 2 },
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PSS_WITH_SHA512, min_modulus_bytes: crypto::SHA512.size() * 2 + 2 },
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PKCS1_WITH_SHA256, min_modulus_bytes: 19 + crypto::SHA256.size() + 11 },
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PKCS1_WITH_SHA384, min_modulus_bytes: 19 + crypto::SHA384.size() + 11 },
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PKCS1_WITH_SHA512, min_modulus_bytes: 19 + crypto::SHA512.size() + 11 },
    struct { scheme: SignatureScheme, min_modulus_bytes: integer } { scheme: PKCS1_WITH_SHA1, min_modulus_bytes: 15 + crypto::SHA1.size() + 11 }
]

function signature_schemes_for_public_key(version: uint16, pub: crypto::PublicKey) -> [SignatureScheme] {
    when pub is {
        &ecdsa::PublicKey as pub => {
            if version < VERSION_TLS13 {
                return [ECDSA_WITH_P256_AND_SHA256, ECDSA_WITH_P384_AND_SHA384, ECDSA_WITH_P521_AND_SHA512, ECDSA_WITH_SHA1]
            }
            when pub.curve is {
                elliptic::p256() => {
                    return [ECDSA_WITH_P256_AND_SHA256]
                }
                elliptic::p384() => {
                    return [ECDSA_WITH_P384_AND_SHA384]
                }
                elliptic::p521() => {
                    return [ECDSA_WITH_P521_AND_SHA512]
                }
                _ => {
                    return nil
                }
            }
        }
        &rsa::PublicKey as pub => {
            let size = pub.size()
            let mutable sig_algs = ([SignatureScheme])::with_capacity(rsa_signature_schemes.length())
            for candidate in rsa_signature_schemes {
                if size >= candidate.min_modulus_bytes {
                    sig_algs = sig_algs.appending(candidate.scheme)
                }
            }
            return sig_algs
        }
        ed25519::PublicKey => {
            return [ED25519]
        }
        &mldsa::PublicKey as pub => {
            when pub.parameters() is {
                mldsa::mldsa44() => {
                    return [MLDSA44]
                }
                mldsa::mldsa65() => {
                    return [MLDSA65]
                }
                mldsa::mldsa87() => {
                    return [MLDSA87]
                }
                _ => {
                    panic("tls: internal error: unknown ML-DSA parameter set: " + pub.parameters().string())
                }
            }
        }
        _ => {
            return nil
        }
    }
}

// select_signature_scheme picks a SignatureScheme from the peer's preference list
// that works with the selected certificate. It's only called for protocol
// versions that support signature algorithms, so TLS 1.2 and 1.3.
function select_signature_scheme(vers: uint16, c: &Certificate, mutable peer_algs: [SignatureScheme]) -> (SignatureScheme, Error) {
    let (priv, ok) = try_as<crypto::Signer>(c.private_key)
    if not ok {
        return (0, unsupported_certificate_error(c))
    }
    if not auth_policy_allows_public_key(priv.public()) {
        return (0, &PolicyError { setting: "tlsauth", value: auth_policy, msg: "tls: certificate" })
    }
    let mutable supported_algs = signature_schemes_for_public_key(vers, priv.public())
    if c.supported_signature_algorithms != nil {
        supported_algs = slices::delete_func(supported_algs, function(sig_alg: SignatureScheme) -> boolean {
            return not is_supported_signature_algorithm(sig_alg, c.supported_signature_algorithms)
        })
    }
    supported_algs = slices::delete_func(supported_algs, function(sig_alg: SignatureScheme) -> boolean {
        return is_disabled_signature_algorithm(vers, sig_alg, false)
    })
    if supported_algs.length() == 0 {
        return (0, unsupported_certificate_error(c))
    }
    if peer_algs.length() == 0 and vers == VERSION_TLS12 {
        if tlssha1.value() != "1" {
            return (0, errors::new("tls: missing signature_algorithms from TLS 1.2 peer"))
        }
        peer_algs = [PKCS1_WITH_SHA1, ECDSA_WITH_SHA1]
    }
    for preferred_alg in peer_algs {
        if is_supported_signature_algorithm(preferred_alg, supported_algs) {
            return (preferred_alg, nil)
        }
    }
    return (0, errors::new("tls: peer doesn't support any of the certificate's signature algorithms"))
}

// unsupported_certificate_error returns a helpful error for certificates with
// an unsupported private key.
function unsupported_certificate_error(cert: &Certificate) -> Error {
    when cert.private_key is {
        rsa::PrivateKey | ecdsa::PrivateKey => {
            return fmt::errorf("tls: unsupported certificate: private key is %T, expected *%T", cert.private_key, cert.private_key)
        }
        &ed25519::PrivateKey => {
            return fmt::errorf("tls: unsupported certificate: private key is *ed25519.PrivateKey, expected ed25519.PrivateKey")
        }
    }
    let (signer, ok) = try_as<crypto::Signer>(cert.private_key)
    if not ok {
        return fmt::errorf("tls: certificate private key (%T) does not implement crypto.Signer", cert.private_key)
    }
    {
        let pub = signer.public()
        when pub is {
            &ecdsa::PublicKey as pub => {
                when pub.curve is {
                    elliptic::p256() => {
                    }
                    elliptic::p384() => {
                    }
                    elliptic::p521() => {
                    }
                    _ => {
                        return fmt::errorf("tls: unsupported certificate curve (%s)", pub.curve.params().name)
                    }
                }
            }
            &rsa::PublicKey => {
                return fmt::errorf("tls: certificate RSA key size too small for supported signature algorithms")
            }
            ed25519::PublicKey => {
            }
            &mldsa::PublicKey => {
                return errors::new("tls: ML-DSA certificates require TLS 1.3")
            }
            _ => {
                return fmt::errorf("tls: unsupported certificate key (%T)", pub)
            }
        }
    }
    if cert.supported_signature_algorithms != nil {
        return fmt::errorf("tls: peer doesn't support the certificate custom signature algorithms")
    }
    return fmt::errorf("tls: internal error: unsupported key (%T)", cert.private_key)
}
