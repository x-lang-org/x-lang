// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/x509/pkcs1.x
module x509

import crypto.rsa
import encoding.asn1
import errors
import internal.godebug
import math.big

// Pkcs1PrivateKey is a structure which mirrors the PKCS #1 ASN.1 for an RSA private key.
struct Pkcs1PrivateKey {
    export version: integer,
    export n: &big::Int,
    export e: integer,
    export d: &big::Int,
    export p: &big::Int,
    export q: &big::Int,
    export dp: &big::Int `asn1:"optional"`,
    export dq: &big::Int `asn1:"optional"`,
    export qinv: &big::Int `asn1:"optional"`,
    export additional_primes: [Pkcs1AdditionalRSAPrime] `asn1:"optional,omitempty"`,
}

struct Pkcs1AdditionalRSAPrime {
    export prime: &big::Int,
    export exp: &big::Int,
    export coeff: &big::Int,
}

// Pkcs1PublicKey reflects the ASN.1 structure of a PKCS #1 public key.
struct Pkcs1PublicKey {
    export n: &big::Int,
    export e: integer,
}

// x509rsacrt, if zero, makes ParsePKCS1PrivateKey ignore and recompute invalid
// CRT values in the RSA private key.
let mutable x509rsacrt = godebug::new("x509rsacrt")

// parse_pkcs1_private_key parses an `RSA` private key in PKCS #1, ASN.1 DER form.
// This kind of key is commonly encoded in PEM blocks of type "RSA PRIVATE KEY".
// Before Go 1.24, the CRT parameters were ignored and recomputed. To restore
// the old behavior, use the GODEBUG=x509rsacrt=0 environment variable.
export function parse_pkcs1_private_key(der: [byte]) -> (&rsa::PrivateKey, Error) {
    let mutable priv = Pkcs1PrivateKey {}
    let (rest, err) = asn1::unmarshal(der, &priv)
    if rest.length() > 0 {
        return (nil, asn1::SyntaxError { msg: "trailing data" })
    }
    if err != nil {
        {
            let (_, err) = asn1::unmarshal(der, &EcPrivateKey {})
            if err == nil {
                return (nil, errors::new("x509: failed to parse private key (use ParseECPrivateKey instead for this key format)"))
            }
        }
        {
            let (_, err) = asn1::unmarshal(der, &Pkcs8 {})
            if err == nil {
                return (nil, errors::new("x509: failed to parse private key (use ParsePKCS8PrivateKey instead for this key format)"))
            }
        }
        return (nil, err)
    }
    if priv.version > 1 {
        return (nil, errors::new("x509: unsupported private key version"))
    }
    if priv.n.sign() <= 0 or priv.d.sign() <= 0 or priv.p.sign() <= 0 or priv.q.sign() <= 0 or (priv.dp != nil and priv.dp.sign() <= 0) or (priv.dq != nil and priv.dq.sign() <= 0) or (priv.qinv != nil and priv.qinv.sign() <= 0) {
        return (nil, errors::new("x509: private key contains zero or negative value"))
    }
    let mutable key = &rsa::PrivateKey {}
    key.public_key = rsa::PublicKey { e: priv.e, n: priv.n }
    key.d = priv.d
    key.primes = ([&big::Int])::with_length(2 + priv.additional_primes.length())
    key.primes[0] = priv.p
    key.primes[1] = priv.q
    key.precomputed.dp = priv.dp
    key.precomputed.dq = priv.dq
    key.precomputed.qinv = priv.qinv
    for (i, a) in priv.additional_primes {
        if a.prime.sign() <= 0 {
            return (nil, errors::new("x509: private key contains zero or negative prime"))
        }
        key.primes[i + 2] = a.prime
    }
    key.precompute()
    {
        let err = key.validate()
        if err != nil {
            if x509rsacrt.value() == "0" {
                key.precomputed.dp = nil
                key.precomputed.dq = nil
                key.precomputed.qinv = nil
                key.precompute()
                {
                    let err = key.validate()
                    if err == nil {
                        x509rsacrt.inc_non_default()
                        return (key, nil)
                    }
                }
            }
            return (nil, err)
        }
    }
    return (key, nil)
}

// marshal_pkcs1_private_key converts an `RSA` private key to PKCS #1, ASN.1 DER form.
// This kind of key is commonly encoded in PEM blocks of type "RSA PRIVATE KEY".
// For a more flexible key format which is not `RSA` specific, use
// `marshal_pkcs8_private_key`.
// The key must have passed validation by calling [rsa.PrivateKey.Validate]
// first. MarshalPKCS1PrivateKey calls [rsa.PrivateKey.Precompute], which may
// modify the key if not already precomputed.
export function marshal_pkcs1_private_key(mutable key: &rsa::PrivateKey) -> [byte] {
    key.precompute()
    let mutable version = 0
    if key.primes.length() > 2 {
        version = 1
    }
    let mutable priv = Pkcs1PrivateKey {
        version: version,
        n: key.public_key.n,
        e: key.public_key.e,
        d: key.d,
        p: key.primes[0],
        q: key.primes[1],
        dp: key.precomputed.dp,
        dq: key.precomputed.dq,
        qinv: key.precomputed.qinv,
    }
    priv.additional_primes = ([Pkcs1AdditionalRSAPrime])::with_length(key.precomputed.crt_values.length())
    for (i, values) in key.precomputed.crt_values {
        priv.additional_primes[i].prime = key.primes[2 + i]
        priv.additional_primes[i].exp = values.exp
        priv.additional_primes[i].coeff = values.coeff
    }
    let (b, _) = asn1::marshal(priv)
    return b
}

// parse_pkcs1_public_key parses an `RSA` public key in PKCS #1, ASN.1 DER form.
// This kind of key is commonly encoded in PEM blocks of type "RSA PUBLIC KEY".
export function parse_pkcs1_public_key(der: [byte]) -> (&rsa::PublicKey, Error) {
    let mutable pub = Pkcs1PublicKey {}
    let (rest, err) = asn1::unmarshal(der, &pub)
    if err != nil {
        {
            let (_, err) = asn1::unmarshal(der, &PublicKeyInfo {})
            if err == nil {
                return (nil, errors::new("x509: failed to parse public key (use ParsePKIXPublicKey instead for this key format)"))
            }
        }
        return (nil, err)
    }
    if rest.length() > 0 {
        return (nil, asn1::SyntaxError { msg: "trailing data" })
    }
    if pub.n.sign() <= 0 or pub.e <= 0 {
        return (nil, errors::new("x509: public key contains zero or negative value"))
    }
    if pub.e > (1 << 31) - 1 {
        return (nil, errors::new("x509: public key contains large public exponent"))
    }
    return (&rsa::PublicKey { e: pub.e, n: pub.n }, nil)
}

// marshal_pkcs1_public_key converts an `RSA` public key to PKCS #1, ASN.1 DER form.
// This kind of key is commonly encoded in PEM blocks of type "RSA PUBLIC KEY".
export function marshal_pkcs1_public_key(key: &rsa::PublicKey) -> [byte] {
    let (der_bytes, _) = asn1::marshal(Pkcs1PublicKey { n: key.n, e: key.e })
    return der_bytes
}
