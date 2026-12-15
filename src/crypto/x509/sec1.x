// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/x509/sec1.x
module x509

import crypto.ecdh
import crypto.ecdsa
import crypto.elliptic
import encoding.asn1
import errors
import fmt

const EC_PRIV_KEY_VERSION = 1

// EcPrivateKey reflects an ASN.1 Elliptic Curve Private Key Structure.
// References:
// RFC 5915
// SEC1 - http://www.secg.org/sec1-v2.pdf
// Per RFC 5915 the NamedCurveOID is marked as ASN.1 OPTIONAL, however in
// most cases it is not.
struct EcPrivateKey {
    export version: integer,
    export private_key: [byte],
    export named_curve_oid: asn1::ObjectIdentifier `asn1:"optional,explicit,tag:0"`,
    export public_key: asn1::BitString `asn1:"optional,explicit,tag:1"`,
}

// parse_ec_private_key parses an EC private key in SEC 1, ASN.1 DER form.
// This kind of key is commonly encoded in PEM blocks of type "EC PRIVATE KEY".
export function parse_ec_private_key(der: [byte]) -> (&ecdsa::PrivateKey, Error) {
    return parse_ec_private_key_inner(nil, der)
}

// marshal_ec_private_key converts an EC private key to SEC 1, ASN.1 DER form.
// This kind of key is commonly encoded in PEM blocks of type "EC PRIVATE KEY".
// For a more flexible key format which is not EC specific, use
// `marshal_pkcs8_private_key`.
export function marshal_ec_private_key(key: &ecdsa::PrivateKey) -> ([byte], Error) {
    let (oid, ok) = oid_from_named_curve(key.public_key.curve)
    if not ok {
        return (nil, errors::new("x509: unknown elliptic curve"))
    }
    return marshal_ec_private_key_with_oid(key, oid)
}

// marshal_ec_private_key_with_oid marshals an EC private key into ASN.1, DER format and
// sets the curve ID to the given OID, or omits it if OID is nil.
function marshal_ec_private_key_with_oid(mutable key: &ecdsa::PrivateKey, oid: asn1::ObjectIdentifier) -> ([byte], Error) {
    let (private_key, mutable err) = key.bytes()
    if err != nil {
        return (nil, err)
    }
    let (public_key, _re_0_1) = key.public_key.bytes()
    err = _re_0_1
    if err != nil {
        return (nil, err)
    }
    return asn1::marshal(EcPrivateKey {
        version: 1,
        private_key: private_key,
        named_curve_oid: oid,
        public_key: asn1::BitString { bytes: public_key },
    })
}

// marshal_ecdh_private_key marshals an EC private key into ASN.1, DER format
// suitable for NIST curves.
function marshal_ecdh_private_key(mutable key: &ecdh::PrivateKey) -> ([byte], Error) {
    return asn1::marshal(EcPrivateKey { version: 1, private_key: key.bytes(), public_key: asn1::BitString { bytes: key.public_key().bytes() } })
}

// parse_ec_private_key_inner parses an ASN.1 Elliptic Curve Private Key Structure.
// The OID for the named curve may be provided from another source (such as
// the PKCS8 container) - if it is provided then use this instead of the OID
// that may exist in the EC private key structure.
function parse_ec_private_key_inner(named_curve_oid: &asn1::ObjectIdentifier, der: [byte]) -> (&ecdsa::PrivateKey, Error) {
    let mutable priv_key = EcPrivateKey {}
    {
        let (_, err) = asn1::unmarshal(der, &priv_key)
        if err != nil {
            {
                let (_, err) = asn1::unmarshal(der, &Pkcs8 {})
                if err == nil {
                    return (nil, errors::new("x509: failed to parse private key (use ParsePKCS8PrivateKey instead for this key format)"))
                }
            }
            {
                let (_, err) = asn1::unmarshal(der, &Pkcs1PrivateKey {})
                if err == nil {
                    return (nil, errors::new("x509: failed to parse private key (use ParsePKCS1PrivateKey instead for this key format)"))
                }
            }
            return (nil, errors::new("x509: failed to parse EC private key: " + err.error()))
        }
    }
    if priv_key.version != EC_PRIV_KEY_VERSION {
        return (nil, fmt::errorf("x509: unknown EC private key version %d", priv_key.version))
    }
    let mutable curve: elliptic::Curve = nil
    if named_curve_oid != nil {
        curve = named_curve_from_oid(*named_curve_oid)
    } else {
        curve = named_curve_from_oid(priv_key.named_curve_oid)
    }
    if curve == nil {
        return (nil, errors::new("x509: unknown elliptic curve"))
    }
    let size = (curve.params().n.bit_len() + 7) / 8
    let private_key = ([byte])::with_length(size)
    while priv_key.private_key.length() > private_key.length() {
        if priv_key.private_key[0] != 0 {
            return (nil, errors::new("x509: invalid private key length"))
        }
        priv_key.private_key = priv_key.private_key[1..]
    }
    private_key[private_key.length() - priv_key.private_key.length()..].copy_from(priv_key.private_key)
    return ecdsa::parse_raw_private_key(curve, private_key)
}
