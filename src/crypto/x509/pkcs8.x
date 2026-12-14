// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/pkcs8.go
module x509

import crypto.ecdh
import crypto.ecdsa
import crypto.ed25519
import crypto.mldsa
import crypto.rsa
import crypto.x509.pkix
import encoding.asn1
import errors
import fmt

// Pkcs8 reflects an ASN.1, PKCS #8 PrivateKey. See
// ftp://ftp.rsasecurity.com/pub/pkcs/pkcs-8/pkcs-8v1_2.asn
// and RFC 5208.
struct Pkcs8 {
    export version: integer,
    export algo: pkix::AlgorithmIdentifier,
    export private_key: [byte],
}

// parse_pkcs8_private_key parses an unencrypted private key in PKCS #8, ASN.1 DER form.
// It returns a *`rsa::PrivateKey`, an *`ecdsa::PrivateKey`, an `ed25519::PrivateKey` (not
// a pointer), a *`mldsa::PrivateKey`, or an *`ecdh::PrivateKey` (for X25519).
// More types might be supported in the future.
// This kind of key is commonly encoded in PEM blocks of type "PRIVATE KEY".
// Before Go 1.24, the CRT parameters of RSA keys were ignored and recomputed.
// To restore the old behavior, use the GODEBUG=x509rsacrt=0 environment variable.
export function parse_pkcs8_private_key(der: [byte]) -> (any, Error) {
    let mutable key: any = nil
    let mutable err: Error = nil
    let mutable priv_key = Pkcs8 {}
    {
        let (_, err) = asn1::unmarshal(der, &priv_key)
        if err != nil {
            {
                let (_, err) = asn1::unmarshal(der, &EcPrivateKey {})
                if err == nil {
                    return (nil, errors::new("x509: failed to parse private key (use ParseECPrivateKey instead for this key format)"))
                }
            }
            {
                let (_, err) = asn1::unmarshal(der, &Pkcs1PrivateKey {})
                if err == nil {
                    return (nil, errors::new("x509: failed to parse private key (use ParsePKCS1PrivateKey instead for this key format)"))
                }
            }
            return (nil, err)
        }
    }
    when {
        priv_key.algo.algorithm.equal(oid_public_key_rsa) => {
            (key, err) = parse_pkcs1_private_key(priv_key.private_key)
            if err != nil {
                return (nil, errors::new("x509: failed to parse RSA private key embedded in PKCS#8: " + err.error()))
            }
            return (key, nil)
        }
        priv_key.algo.algorithm.equal(oid_public_key_ecdsa) => {
            let bytes = priv_key.algo.parameters.full_bytes
            let mutable named_curve_oid = &asn1::ObjectIdentifier::zero()
            {
                let (_, err) = asn1::unmarshal(bytes, named_curve_oid)
                if err != nil {
                    named_curve_oid = nil
                }
            }
            (key, err) = parse_ec_private_key_inner(named_curve_oid, priv_key.private_key)
            if err != nil {
                return (nil, errors::new("x509: failed to parse EC private key embedded in PKCS#8: " + err.error()))
            }
            return (key, nil)
        }
        priv_key.algo.algorithm.equal(oid_public_key_ed25519) => {
            {
                let l = priv_key.algo.parameters.full_bytes.length()
                if l != 0 {
                    return (nil, errors::new("x509: invalid Ed25519 private key parameters"))
                }
            }
            let mutable curve_private_key: [byte] = nil
            {
                let (_, err) = asn1::unmarshal(priv_key.private_key, &curve_private_key)
                if err != nil {
                    return (nil, fmt::errorf("x509: invalid Ed25519 private key: %v", err))
                }
            }
            {
                let l = curve_private_key.length()
                if l != ed25519::SEED_SIZE {
                    return (nil, fmt::errorf("x509: invalid Ed25519 private key length: %d", l))
                }
            }
            return (ed25519::new_key_from_seed(curve_private_key), nil)
        }
        priv_key.algo.algorithm.equal(oid_public_key_mldsa44) | priv_key.algo.algorithm.equal(oid_public_key_mldsa65) | priv_key.algo.algorithm.equal(oid_public_key_mldsa87) => {
            {
                let l = priv_key.algo.parameters.full_bytes.length()
                if l != 0 {
                    return (nil, errors::new("x509: invalid ML-DSA private key parameters"))
                }
            }
            {
                let l = priv_key.private_key.length()
                if l == 0 {
                    return (nil, fmt::errorf("x509: invalid ML-DSA private key length: %d", l))
                }
            }
            when priv_key.private_key[0] is {
                0x80 => {
                }
                0x04 => {
                    return (nil, errors::new("x509: semi-expanded ML-DSA private keys without seed are not supported"))
                }
                0x30 => {
                    return (nil, errors::new("x509: ML-DSA private keys with both seed and expanded key are not supported, use e.g. \"openssl pkey -provparam ml-dsa.output_formats=seed-only\" to convert to a seed-only key"))
                }
                _ => {
                    return (nil, fmt::errorf("x509: invalid ML-DSA private key: invalid ASN.1 tag %02x", priv_key.private_key[0]))
                }
            }
            {
                let l = priv_key.private_key.length()
                if l != 2 + mldsa::PRIVATE_KEY_SIZE {
                    return (nil, fmt::errorf("x509: invalid ML-DSA private key length: %d", l))
                }
            }
            if priv_key.private_key[1] != mldsa::PRIVATE_KEY_SIZE {
                return (nil, fmt::errorf("x509: invalid ML-DSA private key ASN.1 encoding"))
            }
            let (params, ok) = mldsa_parameters_from_oid(priv_key.algo.algorithm)
            if not ok {
                return (nil, errors::new("x509: unknown ML-DSA parameters"))
            }
            return mldsa::new_private_key(params, priv_key.private_key[2..])
        }
        priv_key.algo.algorithm.equal(oid_public_key_x25519) => {
            {
                let l = priv_key.algo.parameters.full_bytes.length()
                if l != 0 {
                    return (nil, errors::new("x509: invalid X25519 private key parameters"))
                }
            }
            let mutable curve_private_key: [byte] = nil
            {
                let (_, err) = asn1::unmarshal(priv_key.private_key, &curve_private_key)
                if err != nil {
                    return (nil, fmt::errorf("x509: invalid X25519 private key: %v", err))
                }
            }
            return ecdh::x25519().new_private_key(curve_private_key)
        }
        _ => {
            return (nil, fmt::errorf("x509: PKCS#8 wrapping contained private key with unknown algorithm: %v", priv_key.algo.algorithm))
        }
    }
}

// marshal_pkcs8_private_key converts a private key to PKCS #8, ASN.1 DER form.
// The following key types are currently supported: *`rsa::PrivateKey`,
// *`ecdsa::PrivateKey`, `ed25519::PrivateKey` (not a pointer), *`mldsa::PrivateKey`,
// and *`ecdh::PrivateKey`. Unsupported key types result in an error.
// This kind of key is commonly encoded in PEM blocks of type "PRIVATE KEY".
// MarshalPKCS8PrivateKey runs [rsa.PrivateKey.Precompute] on RSA keys.
export function marshal_pkcs8_private_key(key: any) -> ([byte], Error) {
    let mutable priv_key = Pkcs8 {}
    when key is {
        &rsa::PrivateKey as k => {
            priv_key.algo = pkix::AlgorithmIdentifier { algorithm: oid_public_key_rsa, parameters: asn1::null_raw_value }
            k.precompute()
            {
                let err = k.validate()
                if err != nil {
                    return (nil, err)
                }
            }
            priv_key.private_key = marshal_pkcs1_private_key(k)
        }
        &ecdsa::PrivateKey as k => {
            let (oid, ok) = oid_from_named_curve(k.public_key.curve)
            if not ok {
                return (nil, errors::new("x509: unknown curve while marshaling to PKCS#8"))
            }
            let (oid_bytes, mutable err) = asn1::marshal(oid)
            if err != nil {
                return (nil, errors::new("x509: failed to marshal curve OID: " + err.error()))
            }
            priv_key.algo = pkix::AlgorithmIdentifier { algorithm: oid_public_key_ecdsa, parameters: asn1::RawValue { full_bytes: oid_bytes } }
            {
                (priv_key.private_key, err) = marshal_ec_private_key_with_oid(k, nil)
                if err != nil {
                    return (nil, errors::new("x509: failed to marshal EC private key while building PKCS#8: " + err.error()))
                }
            }
        }
        ed25519::PrivateKey as k => {
            priv_key.algo = pkix::AlgorithmIdentifier { algorithm: oid_public_key_ed25519 }
            let (curve_private_key, err) = asn1::marshal(k.seed())
            if err != nil {
                return (nil, fmt::errorf("x509: failed to marshal private key: %v", err))
            }
            priv_key.private_key = curve_private_key
        }
        &mldsa::PrivateKey as k => {
            let (oid, ok) = oid_from_mldsa_parameters(k.public_key().parameters())
            if not ok {
                return (nil, errors::new("x509: unknown ML-DSA parameters while marshaling to PKCS#8"))
            }
            priv_key.algo = pkix::AlgorithmIdentifier { algorithm: oid }
            priv_key.private_key = [0x80, mldsa::PRIVATE_KEY_SIZE].extend(k.bytes())
        }
        &ecdh::PrivateKey as k => {
            if k.curve() == ecdh::x25519() {
                priv_key.algo = pkix::AlgorithmIdentifier { algorithm: oid_public_key_x25519 }
                let mutable err: Error = nil
                {
                    (priv_key.private_key, err) = asn1::marshal(k.bytes())
                    if err != nil {
                        return (nil, fmt::errorf("x509: failed to marshal private key: %v", err))
                    }
                }
            } else {
                let (oid, ok) = oid_from_ecdh_curve(k.curve())
                if not ok {
                    return (nil, errors::new("x509: unknown curve while marshaling to PKCS#8"))
                }
                let (oid_bytes, mutable err) = asn1::marshal(oid)
                if err != nil {
                    return (nil, errors::new("x509: failed to marshal curve OID: " + err.error()))
                }
                priv_key.algo = pkix::AlgorithmIdentifier { algorithm: oid_public_key_ecdsa, parameters: asn1::RawValue { full_bytes: oid_bytes } }
                {
                    (priv_key.private_key, err) = marshal_ecdh_private_key(k)
                    if err != nil {
                        return (nil, errors::new("x509: failed to marshal EC private key while building PKCS#8: " + err.error()))
                    }
                }
            }
        }
        _ => {
            return (nil, fmt::errorf("x509: unknown key type while marshaling PKCS#8: %T", key))
        }
    }
    return asn1::marshal(priv_key)
}
