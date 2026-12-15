// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package x509 implements a subset of the X.509 standard.
//
// It allows parsing and generating certificates, certificate signing
// requests, certificate revocation lists, and encoded public and private keys.
// It provides a certificate verifier, complete with a chain builder.
//
// The package targets the X.509 technical profile defined by the IETF (RFC
// 2459/3280/5280), and as further restricted by the CA/Browser Forum Baseline
// Requirements. There is minimal support for features outside of these
// profiles, as the primary goal of the package is to provide compatibility
// with the publicly trusted TLS certificate ecosystem and its policies and
// constraints.
//
// On macOS and Windows, certificate verification is handled by system APIs, but
// the package aims to apply consistent validation rules across operating
// systems.

// X 0.0.1 — src/crypto/x509/x509.x
module x509

import bytes
import crypto
import crypto.ecdh
import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.fips140
import crypto.mldsa
import crypto.rsa
import crypto.sha1
import crypto.sha256
import crypto.x509.pkix
import encoding.asn1
import encoding.pem
import errors
import fmt
import internal.godebug
import io
import math.big
import net
import net.url
import strconv
import time
import unicode
import crypto.sha1 as _
import crypto.sha256 as _
import crypto.sha512 as _
import "golang.org/x/crypto/cryptobyte"
import "golang.org/x/crypto/cryptobyte/asn1" as cryptobyte_asn1

// PkixPublicKey reflects a PKIX public key structure. See SubjectPublicKeyInfo
// in RFC 3280.
struct PkixPublicKey {
    export algo: pkix::AlgorithmIdentifier,
    export bit_string: asn1::BitString,
}

// parse_pkix_public_key parses a public key in PKIX, ASN.1 DER form. The encoded
// public key is a SubjectPublicKeyInfo structure (see RFC 5280, Section 4.1).
// It returns a *`rsa::PublicKey`, *`dsa::PublicKey`, *`ecdsa::PublicKey`,
// `ed25519::PublicKey` (not a pointer), *`mldsa::PublicKey`, or *`ecdh::PublicKey`
// (for X25519). More types might be supported in the future.
// This kind of key is commonly encoded in PEM blocks of type "PUBLIC KEY".
export function parse_pkix_public_key(der_bytes: [byte]) -> (any, Error) {
    let mutable pki = PublicKeyInfo {}
    {
        let (rest, err) = asn1::unmarshal(der_bytes, &pki)
        if err != nil {
            {
                let (_, err) = asn1::unmarshal(der_bytes, &Pkcs1PublicKey {})
                if err == nil {
                    return (nil, errors::new("x509: failed to parse public key (use ParsePKCS1PublicKey instead for this key format)"))
                }
            }
            return (nil, err)
        } else if rest.length() != 0 {
            return (nil, errors::new("x509: trailing data after ASN.1 of public-key"))
        }
    }
    return parse_public_key(&pki)
}

function marshal_public_key(pub: any) -> ([byte], pkix::AlgorithmIdentifier, Error) {
    let mutable public_key_bytes: [byte] = nil
    let mutable public_key_algorithm = pkix::AlgorithmIdentifier {}
    let mutable err: Error = nil
    {
        let pub = pub
        when pub is {
            &rsa::PublicKey as pub => {
                (public_key_bytes, err) = asn1::marshal(Pkcs1PublicKey { n: pub.n, e: pub.e })
                if err != nil {
                    return (nil, pkix::AlgorithmIdentifier {}, err)
                }
                public_key_algorithm.algorithm = oid_public_key_rsa
                public_key_algorithm.parameters = asn1::null_raw_value
            }
            &ecdsa::PublicKey as pub => {
                let (oid, ok) = oid_from_named_curve(pub.curve)
                if not ok {
                    return (nil, pkix::AlgorithmIdentifier {}, errors::new("x509: unsupported elliptic curve"))
                }
                (public_key_bytes, err) = pub.bytes()
                if err != nil {
                    return (nil, pkix::AlgorithmIdentifier {}, err)
                }
                public_key_algorithm.algorithm = oid_public_key_ecdsa
                let mutable param_bytes: [byte] = nil
                (param_bytes, err) = asn1::marshal(oid)
                if err != nil {
                    return (public_key_bytes, public_key_algorithm, err)
                }
                public_key_algorithm.parameters.full_bytes = param_bytes
            }
            ed25519::PublicKey as pub => {
                public_key_bytes = pub
                public_key_algorithm.algorithm = oid_public_key_ed25519
            }
            &mldsa::PublicKey as pub => {
                let (oid, ok) = oid_from_mldsa_parameters(pub.parameters())
                if not ok {
                    return (nil, pkix::AlgorithmIdentifier {}, errors::new("x509: unsupported ML-DSA parameters"))
                }
                public_key_bytes = pub.bytes()
                public_key_algorithm.algorithm = oid
            }
            &ecdh::PublicKey as pub => {
                public_key_bytes = pub.bytes()
                if pub.curve() == ecdh::x25519() {
                    public_key_algorithm.algorithm = oid_public_key_x25519
                } else {
                    let (oid, ok) = oid_from_ecdh_curve(pub.curve())
                    if not ok {
                        return (nil, pkix::AlgorithmIdentifier {}, errors::new("x509: unsupported elliptic curve"))
                    }
                    public_key_algorithm.algorithm = oid_public_key_ecdsa
                    let mutable param_bytes: [byte] = nil
                    (param_bytes, err) = asn1::marshal(oid)
                    if err != nil {
                        return (public_key_bytes, public_key_algorithm, err)
                    }
                    public_key_algorithm.parameters.full_bytes = param_bytes
                }
            }
            _ => {
                return (nil, pkix::AlgorithmIdentifier {}, fmt::errorf("x509: unsupported public key type: %T", pub))
            }
        }
    }
    return (public_key_bytes, public_key_algorithm, nil)
}

// marshal_pkix_public_key converts a public key to PKIX, ASN.1 DER form.
// The encoded public key is a SubjectPublicKeyInfo structure
// (see RFC 5280, Section 4.1).
// The following key types are currently supported: *`rsa::PublicKey`,
// *`ecdsa::PublicKey`, `ed25519::PublicKey` (not a pointer), *`mldsa::PublicKey`,
// and *`ecdh::PublicKey`. Unsupported key types result in an error.
// This kind of key is commonly encoded in PEM blocks of type "PUBLIC KEY".
export function marshal_pkix_public_key(pub: any) -> ([byte], Error) {
    let mutable public_key_bytes: [byte] = nil
    let mutable public_key_algorithm = pkix::AlgorithmIdentifier {}
    let mutable err: Error = nil
    {
        (public_key_bytes, public_key_algorithm, err) = marshal_public_key(pub)
        if err != nil {
            return (nil, err)
        }
    }
    let pkix = PkixPublicKey { algo: public_key_algorithm, bit_string: asn1::BitString { bytes: public_key_bytes, bit_length: 8 * public_key_bytes.length() } }
    let (ret, _) = asn1::marshal(pkix)
    return (ret, nil)
}

struct Certificate_inner {
    export tbs_certificate: TbsCertificate,
    export signature_algorithm: pkix::AlgorithmIdentifier,
    export signature_value: asn1::BitString,
}

struct TbsCertificate {
    export raw: asn1::RawContent,
    export version: integer `asn1:"optional,explicit,default:0,tag:0"`,
    export serial_number: &big::Int,
    export signature_algorithm: pkix::AlgorithmIdentifier,
    export issuer: asn1::RawValue,
    export validity: Validity,
    export subject: asn1::RawValue,
    export public_key: PublicKeyInfo,
    export unique_id: asn1::BitString `asn1:"optional,tag:1"`,
    export subject_unique_id: asn1::BitString `asn1:"optional,tag:2"`,
    export extensions: [pkix::Extension] `asn1:"omitempty,optional,explicit,tag:3"`,
}

struct DsaAlgorithmParameters {
    export p: &big::Int,
    export q: &big::Int,
    export g: &big::Int,
}

struct Validity {
    export not_before: time::Time,
    export not_after: time::Time,
}

struct PublicKeyInfo {
    export raw: asn1::RawContent,
    export algorithm: pkix::AlgorithmIdentifier,
    export public_key: asn1::BitString,
}

// RFC 5280,  4.2.1.1
struct AuthKeyId {
    export id: [byte] `asn1:"optional,tag:0"`,
}

export type SignatureAlgorithm = integer

export const UNKNOWN_SIGNATURE_ALGORITHM: SignatureAlgorithm = 0

export const MD2_WITH_RSA: SignatureAlgorithm = 1

export const MD5_WITH_RSA: SignatureAlgorithm = 2

export const SHA1_WITH_RSA: SignatureAlgorithm = 3

export const SHA256_WITH_RSA: SignatureAlgorithm = 4

export const SHA384_WITH_RSA: SignatureAlgorithm = 5

export const SHA512_WITH_RSA: SignatureAlgorithm = 6

export const DSA_WITH_SHA1: SignatureAlgorithm = 7

export const DSA_WITH_SHA256: SignatureAlgorithm = 8

export const ECDSA_WITH_SHA1: SignatureAlgorithm = 9

export const ECDSA_WITH_SHA256: SignatureAlgorithm = 10

export const ECDSA_WITH_SHA384: SignatureAlgorithm = 11

export const ECDSA_WITH_SHA512: SignatureAlgorithm = 12

export const SHA256_WITH_RSAPSS: SignatureAlgorithm = 13

export const SHA384_WITH_RSAPSS: SignatureAlgorithm = 14

export const SHA512_WITH_RSAPSS: SignatureAlgorithm = 15

export const PURE_ED25519: SignatureAlgorithm = 16

export const MLDSA44: SignatureAlgorithm = 17

export const MLDSA65: SignatureAlgorithm = 18

export const MLDSA87: SignatureAlgorithm = 19

function (algo: SignatureAlgorithm).is_rsapss() -> boolean {
    for details in signature_algorithm_details {
        if details.algo == algo {
            return details.is_rsapss
        }
    }
    return false
}

function (algo: SignatureAlgorithm).hash_func() -> crypto::Hash {
    for details in signature_algorithm_details {
        if details.algo == algo {
            return details.hash
        }
    }
    return 0 as crypto::Hash
}

export function (algo: SignatureAlgorithm).string() -> string {
    for details in signature_algorithm_details {
        if details.algo == algo {
            return details.name
        }
    }
    return strconv::itoa(algo as integer)
}

export type PublicKeyAlgorithm = integer

export const UNKNOWN_PUBLIC_KEY_ALGORITHM: PublicKeyAlgorithm = 0

export const RSA: PublicKeyAlgorithm = 1

export const DSA: PublicKeyAlgorithm = 2

export const ECDSA: PublicKeyAlgorithm = 3

export const ED25519: PublicKeyAlgorithm = 4

export const MLDSA: PublicKeyAlgorithm = 5

let public_key_algo_name = ([string; 6]) { "", "RSA", "DSA", "ECDSA", "Ed25519", "ML-DSA" }

export function (algo: PublicKeyAlgorithm).string() -> string {
    if 0 < algo and algo as integer < public_key_algo_name.length() {
        return public_key_algo_name[algo]
    }
    return strconv::itoa(algo as integer)
}

let oid_signature_md5_with_rsa = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 4 }

let oid_signature_sha1_with_rsa = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 5 }

let oid_signature_sha256_with_rsa = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 11 }

let oid_signature_sha384_with_rsa = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 12 }

let oid_signature_sha512_with_rsa = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 13 }

let oid_signature_rsapss = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 10 }

let oid_signature_dsa_with_sha1 = asn1::ObjectIdentifier { 1, 2, 840, 10040, 4, 3 }

let oid_signature_dsa_with_sha256 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 3, 2 }

let oid_signature_ecdsa_with_sha1 = asn1::ObjectIdentifier { 1, 2, 840, 10045, 4, 1 }

let oid_signature_ecdsa_with_sha256 = asn1::ObjectIdentifier { 1, 2, 840, 10045, 4, 3, 2 }

let oid_signature_ecdsa_with_sha384 = asn1::ObjectIdentifier { 1, 2, 840, 10045, 4, 3, 3 }

let oid_signature_ecdsa_with_sha512 = asn1::ObjectIdentifier { 1, 2, 840, 10045, 4, 3, 4 }

let oid_signature_ed25519 = asn1::ObjectIdentifier { 1, 3, 101, 112 }

let oid_sha256 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 2, 1 }

let oid_sha384 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 2, 2 }

let oid_sha512 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 2, 3 }

let oid_mgf1 = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 8 }

// oid_iso_signature_sha1_with_rsa means the same as oidSignatureSHA1WithRSA
// but it's specified by ISO. Microsoft's makecert.exe has been known
// to produce certificates with this OID.
let oid_iso_signature_sha1_with_rsa = asn1::ObjectIdentifier { 1, 3, 14, 3, 2, 29 }

let signature_algorithm_details: [struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean }] = [struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: MD5_WITH_RSA,
    name: "MD5-RSA",
    oid: oid_signature_md5_with_rsa,
    params: asn1::null_raw_value,
    pub_key_algo: RSA,
    hash: crypto::MD5,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA1_WITH_RSA,
    name: "SHA1-RSA",
    oid: oid_signature_sha1_with_rsa,
    params: asn1::null_raw_value,
    pub_key_algo: RSA,
    hash: crypto::SHA1,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA1_WITH_RSA,
    name: "SHA1-RSA",
    oid: oid_iso_signature_sha1_with_rsa,
    params: asn1::null_raw_value,
    pub_key_algo: RSA,
    hash: crypto::SHA1,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA256_WITH_RSA,
    name: "SHA256-RSA",
    oid: oid_signature_sha256_with_rsa,
    params: asn1::null_raw_value,
    pub_key_algo: RSA,
    hash: crypto::SHA256,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA384_WITH_RSA,
    name: "SHA384-RSA",
    oid: oid_signature_sha384_with_rsa,
    params: asn1::null_raw_value,
    pub_key_algo: RSA,
    hash: crypto::SHA384,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA512_WITH_RSA,
    name: "SHA512-RSA",
    oid: oid_signature_sha512_with_rsa,
    params: asn1::null_raw_value,
    pub_key_algo: RSA,
    hash: crypto::SHA512,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA256_WITH_RSAPSS,
    name: "SHA256-RSAPSS",
    oid: oid_signature_rsapss,
    params: pss_parameters_sha256,
    pub_key_algo: RSA,
    hash: crypto::SHA256,
    is_rsapss: true,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA384_WITH_RSAPSS,
    name: "SHA384-RSAPSS",
    oid: oid_signature_rsapss,
    params: pss_parameters_sha384,
    pub_key_algo: RSA,
    hash: crypto::SHA384,
    is_rsapss: true,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: SHA512_WITH_RSAPSS,
    name: "SHA512-RSAPSS",
    oid: oid_signature_rsapss,
    params: pss_parameters_sha512,
    pub_key_algo: RSA,
    hash: crypto::SHA512,
    is_rsapss: true,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: DSA_WITH_SHA1,
    name: "DSA-SHA1",
    oid: oid_signature_dsa_with_sha1,
    params: empty_raw_value,
    pub_key_algo: DSA,
    hash: crypto::SHA1,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: DSA_WITH_SHA256,
    name: "DSA-SHA256",
    oid: oid_signature_dsa_with_sha256,
    params: empty_raw_value,
    pub_key_algo: DSA,
    hash: crypto::SHA256,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: ECDSA_WITH_SHA1,
    name: "ECDSA-SHA1",
    oid: oid_signature_ecdsa_with_sha1,
    params: empty_raw_value,
    pub_key_algo: ECDSA,
    hash: crypto::SHA1,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: ECDSA_WITH_SHA256,
    name: "ECDSA-SHA256",
    oid: oid_signature_ecdsa_with_sha256,
    params: empty_raw_value,
    pub_key_algo: ECDSA,
    hash: crypto::SHA256,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: ECDSA_WITH_SHA384,
    name: "ECDSA-SHA384",
    oid: oid_signature_ecdsa_with_sha384,
    params: empty_raw_value,
    pub_key_algo: ECDSA,
    hash: crypto::SHA384,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: ECDSA_WITH_SHA512,
    name: "ECDSA-SHA512",
    oid: oid_signature_ecdsa_with_sha512,
    params: empty_raw_value,
    pub_key_algo: ECDSA,
    hash: crypto::SHA512,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: PURE_ED25519,
    name: "Ed25519",
    oid: oid_signature_ed25519,
    params: empty_raw_value,
    pub_key_algo: ED25519,
    hash: 0 as crypto::Hash,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: MLDSA44,
    name: "ML-DSA-44",
    oid: oid_public_key_mldsa44,
    params: empty_raw_value,
    pub_key_algo: MLDSA,
    hash: 0 as crypto::Hash,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: MLDSA65,
    name: "ML-DSA-65",
    oid: oid_public_key_mldsa65,
    params: empty_raw_value,
    pub_key_algo: MLDSA,
    hash: 0 as crypto::Hash,
    is_rsapss: false,
}, struct { algo: SignatureAlgorithm, name: string, oid: asn1::ObjectIdentifier, params: asn1::RawValue, pub_key_algo: PublicKeyAlgorithm, hash: crypto::Hash, is_rsapss: boolean } {
    algo: MLDSA87,
    name: "ML-DSA-87",
    oid: oid_public_key_mldsa87,
    params: empty_raw_value,
    pub_key_algo: MLDSA,
    hash: 0 as crypto::Hash,
    is_rsapss: false,
}]

let empty_raw_value = asn1::RawValue {}

let pss_parameters_sha256 = asn1::RawValue { full_bytes: [
    48, 52, 160, 15, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0, 161, 28, 48, 26, 6,
    9, 42, 134, 72, 134, 247, 13, 1, 1, 8, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 1, 5, 0,
    162, 3, 2, 1, 32
] }

let pss_parameters_sha384 = asn1::RawValue { full_bytes: [
    48, 52, 160, 15, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 2, 5, 0, 161, 28, 48, 26, 6,
    9, 42, 134, 72, 134, 247, 13, 1, 1, 8, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 2, 5, 0,
    162, 3, 2, 1, 48
] }

let pss_parameters_sha512 = asn1::RawValue { full_bytes: [
    48, 52, 160, 15, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 3, 5, 0, 161, 28, 48, 26, 6,
    9, 42, 134, 72, 134, 247, 13, 1, 1, 8, 48, 13, 6, 9, 96, 134, 72, 1, 101, 3, 4, 2, 3, 5, 0,
    162, 3, 2, 1, 64
] }

// PssParameters reflects the parameters in an AlgorithmIdentifier that
// specifies RSA PSS. See RFC 3447, Appendix A.2.3.
struct PssParameters {
    export hash: pkix::AlgorithmIdentifier `asn1:"explicit,tag:0"`,
    export mgf: pkix::AlgorithmIdentifier `asn1:"explicit,tag:1"`,
    export salt_length: integer `asn1:"explicit,tag:2"`,
    export trailer_field: integer `asn1:"optional,explicit,tag:3,default:1"`,
}

function get_signature_algorithm_from_ai(ai: pkix::AlgorithmIdentifier) -> SignatureAlgorithm {
    if ai.algorithm.equal(oid_signature_ed25519) or ai.algorithm.equal(oid_public_key_mldsa44) or ai.algorithm.equal(oid_public_key_mldsa65) or ai.algorithm.equal(oid_public_key_mldsa87) {
        if ai.parameters.full_bytes.length() != 0 {
            return UNKNOWN_SIGNATURE_ALGORITHM
        }
    }
    if not ai.algorithm.equal(oid_signature_rsapss) {
        for details in signature_algorithm_details {
            if ai.algorithm.equal(details.oid) {
                return details.algo
            }
        }
        return UNKNOWN_SIGNATURE_ALGORITHM
    }
    let mutable params = PssParameters {}
    {
        let (_, err) = asn1::unmarshal(ai.parameters.full_bytes, &params)
        if err != nil {
            return UNKNOWN_SIGNATURE_ALGORITHM
        }
    }
    let mutable mgf1_hash_func = pkix::AlgorithmIdentifier {}
    {
        let (_, err) = asn1::unmarshal(params.mgf.parameters.full_bytes, &mgf1_hash_func)
        if err != nil {
            return UNKNOWN_SIGNATURE_ALGORITHM
        }
    }
    if (params.hash.parameters.full_bytes.length() != 0 and not bytes::equal(params.hash.parameters.full_bytes, asn1::null_bytes)) or not params.mgf.algorithm.equal(oid_mgf1) or not mgf1_hash_func.algorithm.equal(params.hash.algorithm) or (mgf1_hash_func.parameters.full_bytes.length() != 0 and not bytes::equal(mgf1_hash_func.parameters.full_bytes, asn1::null_bytes)) or params.trailer_field != 1 {
        return UNKNOWN_SIGNATURE_ALGORITHM
    }
    when {
        params.hash.algorithm.equal(oid_sha256) and params.salt_length == 32 => {
            return SHA256_WITH_RSAPSS
        }
        params.hash.algorithm.equal(oid_sha384) and params.salt_length == 48 => {
            return SHA384_WITH_RSAPSS
        }
        params.hash.algorithm.equal(oid_sha512) and params.salt_length == 64 => {
            return SHA512_WITH_RSAPSS
        }
    }
    return UNKNOWN_SIGNATURE_ALGORITHM
}

// RFC 3279, 2.3 Public Key Algorithms
// pkcs-1 OBJECT IDENTIFIER ::== { iso(1) member-body(2) us(840)
// rsadsi(113549) pkcs(1) 1 }
// rsaEncryption OBJECT IDENTIFIER ::== { pkcs1-1 1 }
// id-dsa OBJECT IDENTIFIER ::== { iso(1) member-body(2) us(840)
// x9-57(10040) x9cm(4) 1 }
let oid_public_key_rsa = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 1, 1 }

let oid_public_key_dsa = asn1::ObjectIdentifier { 1, 2, 840, 10040, 4, 1 }

// RFC 5480, 2.1.1 Unrestricted Algorithm Identifier and Parameters
// id-ecPublicKey OBJECT IDENTIFIER ::= {
// iso(1) member-body(2) us(840) ansi-X9-62(10045) keyType(2) 1 }
let oid_public_key_ecdsa = asn1::ObjectIdentifier { 1, 2, 840, 10045, 2, 1 }

// RFC 8410, Section 3
// id-X25519    OBJECT IDENTIFIER ::= { 1 3 101 110 }
// id-Ed25519   OBJECT IDENTIFIER ::= { 1 3 101 112 }
let oid_public_key_x25519 = asn1::ObjectIdentifier { 1, 3, 101, 110 }

let oid_public_key_ed25519 = asn1::ObjectIdentifier { 1, 3, 101, 112 }

// RFC 9881, Section 2
// id-ml-dsa-44 OBJECT IDENTIFIER ::= { joint-iso-itu-t(2)
// country(16) us(840) organization(1) gov(101) csor(3)
// nistAlgorithm(4) sigAlgs(3) id-ml-dsa-44(17) }
// id-ml-dsa-65 OBJECT IDENTIFIER ::= { joint-iso-itu-t(2)
// country(16) us(840) organization(1) gov(101) csor(3)
// nistAlgorithm(4) sigAlgs(3) id-ml-dsa-65(18) }
// id-ml-dsa-87 OBJECT IDENTIFIER ::= { joint-iso-itu-t(2)
// country(16) us(840) organization(1) gov(101) csor(3)
// nistAlgorithm(4) sigAlgs(3) id-ml-dsa-87(19) }
let oid_public_key_mldsa44 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 3, 17 }

let oid_public_key_mldsa65 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 3, 18 }

let oid_public_key_mldsa87 = asn1::ObjectIdentifier { 2, 16, 840, 1, 101, 3, 4, 3, 19 }

// get_public_key_algorithm_from_oid returns the exposed PublicKeyAlgorithm
// identifier for public key types supported in certificates and CSRs. Marshal
// and Parse functions may support a different set of public key types.
function get_public_key_algorithm_from_oid(oid: asn1::ObjectIdentifier) -> PublicKeyAlgorithm {
    when {
        oid.equal(oid_public_key_rsa) => {
            return RSA
        }
        oid.equal(oid_public_key_dsa) => {
            return DSA
        }
        oid.equal(oid_public_key_ecdsa) => {
            return ECDSA
        }
        oid.equal(oid_public_key_ed25519) => {
            return ED25519
        }
        oid.equal(oid_public_key_mldsa44) | oid.equal(oid_public_key_mldsa65) | oid.equal(oid_public_key_mldsa87) => {
            if fips140::version() == "v1.0.0" {
                return UNKNOWN_PUBLIC_KEY_ALGORITHM
            }
            return MLDSA
        }
    }
    return UNKNOWN_PUBLIC_KEY_ALGORITHM
}

let oid_named_curve_p224 = asn1::ObjectIdentifier { 1, 3, 132, 0, 33 }

let oid_named_curve_p256 = asn1::ObjectIdentifier { 1, 2, 840, 10045, 3, 1, 7 }

let oid_named_curve_p384 = asn1::ObjectIdentifier { 1, 3, 132, 0, 34 }

let oid_named_curve_p521 = asn1::ObjectIdentifier { 1, 3, 132, 0, 35 }

function named_curve_from_oid(oid: asn1::ObjectIdentifier) -> elliptic::Curve {
    when {
        oid.equal(oid_named_curve_p224) => {
            return elliptic::p224()
        }
        oid.equal(oid_named_curve_p256) => {
            return elliptic::p256()
        }
        oid.equal(oid_named_curve_p384) => {
            return elliptic::p384()
        }
        oid.equal(oid_named_curve_p521) => {
            return elliptic::p521()
        }
    }
    return nil
}

function oid_from_named_curve(curve: elliptic::Curve) -> (asn1::ObjectIdentifier, boolean) {
    when curve is {
        elliptic::p224() => {
            return (oid_named_curve_p224, true)
        }
        elliptic::p256() => {
            return (oid_named_curve_p256, true)
        }
        elliptic::p384() => {
            return (oid_named_curve_p384, true)
        }
        elliptic::p521() => {
            return (oid_named_curve_p521, true)
        }
    }
    return (nil, false)
}

function oid_from_ecdh_curve(curve: ecdh::Curve) -> (asn1::ObjectIdentifier, boolean) {
    when curve is {
        ecdh::x25519() => {
            return (oid_public_key_x25519, true)
        }
        ecdh::p256() => {
            return (oid_named_curve_p256, true)
        }
        ecdh::p384() => {
            return (oid_named_curve_p384, true)
        }
        ecdh::p521() => {
            return (oid_named_curve_p521, true)
        }
    }
    return (nil, false)
}

function mldsa_parameters_from_oid(oid: asn1::ObjectIdentifier) -> (mldsa::Parameters, boolean) {
    when {
        oid.equal(oid_public_key_mldsa44) => {
            return (mldsa::mldsa44(), true)
        }
        oid.equal(oid_public_key_mldsa65) => {
            return (mldsa::mldsa65(), true)
        }
        oid.equal(oid_public_key_mldsa87) => {
            return (mldsa::mldsa87(), true)
        }
    }
    return (mldsa::Parameters {}, false)
}

function oid_from_mldsa_parameters(params: mldsa::Parameters) -> (asn1::ObjectIdentifier, boolean) {
    when {
        params == mldsa::mldsa44() => {
            return (oid_public_key_mldsa44, true)
        }
        params == mldsa::mldsa65() => {
            return (oid_public_key_mldsa65, true)
        }
        params == mldsa::mldsa87() => {
            return (oid_public_key_mldsa87, true)
        }
    }
    return (nil, false)
}

// KeyUsage represents the set of actions that are valid for a given key. It's
// a bitmap of the KeyUsage* constants.
export type KeyUsage = integer

export const KEY_USAGE_DIGITAL_SIGNATURE: KeyUsage = 1

export const KEY_USAGE_CONTENT_COMMITMENT: KeyUsage = 2

export const KEY_USAGE_KEY_ENCIPHERMENT: KeyUsage = 4

export const KEY_USAGE_DATA_ENCIPHERMENT: KeyUsage = 8

export const KEY_USAGE_KEY_AGREEMENT: KeyUsage = 16

export const KEY_USAGE_CERT_SIGN: KeyUsage = 32

export const KEY_USAGE_CRL_SIGN: KeyUsage = 64

export const KEY_USAGE_ENCIPHER_ONLY: KeyUsage = 128

export const KEY_USAGE_DECIPHER_ONLY: KeyUsage = 256

let oid_ext_key_usage_any = asn1::ObjectIdentifier { 2, 5, 29, 37, 0 }

let oid_ext_key_usage_server_auth = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 1 }

let oid_ext_key_usage_client_auth = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 2 }

let oid_ext_key_usage_code_signing = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 3 }

let oid_ext_key_usage_email_protection = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 4 }

let oid_ext_key_usage_ipsec_end_system = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 5 }

let oid_ext_key_usage_ipsec_tunnel = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 6 }

let oid_ext_key_usage_ipsec_user = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 7 }

let oid_ext_key_usage_time_stamping = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 8 }

let oid_ext_key_usage_ocsp_signing = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 3, 9 }

let oid_ext_key_usage_microsoft_server_gated_crypto = asn1::ObjectIdentifier { 1, 3, 6, 1, 4, 1, 311, 10, 3, 3 }

let oid_ext_key_usage_netscape_server_gated_crypto = asn1::ObjectIdentifier { 2, 16, 840, 1, 113730, 4, 1 }

let oid_ext_key_usage_microsoft_commercial_code_signing = asn1::ObjectIdentifier { 1, 3, 6, 1, 4, 1, 311, 2, 1, 22 }

let oid_ext_key_usage_microsoft_kernel_code_signing = asn1::ObjectIdentifier { 1, 3, 6, 1, 4, 1, 311, 61, 1, 1 }

// ExtKeyUsage represents an extended set of actions that are valid for a given key.
// Each of the ExtKeyUsage* constants define a unique action.
export type ExtKeyUsage = integer

export const EXT_KEY_USAGE_ANY: ExtKeyUsage = 0

export const EXT_KEY_USAGE_SERVER_AUTH: ExtKeyUsage = 1

export const EXT_KEY_USAGE_CLIENT_AUTH: ExtKeyUsage = 2

export const EXT_KEY_USAGE_CODE_SIGNING: ExtKeyUsage = 3

export const EXT_KEY_USAGE_EMAIL_PROTECTION: ExtKeyUsage = 4

export const EXT_KEY_USAGE_IPSEC_END_SYSTEM: ExtKeyUsage = 5

export const EXT_KEY_USAGE_IPSEC_TUNNEL: ExtKeyUsage = 6

export const EXT_KEY_USAGE_IPSEC_USER: ExtKeyUsage = 7

export const EXT_KEY_USAGE_TIME_STAMPING: ExtKeyUsage = 8

export const EXT_KEY_USAGE_OCSP_SIGNING: ExtKeyUsage = 9

export const EXT_KEY_USAGE_MICROSOFT_SERVER_GATED_CRYPTO: ExtKeyUsage = 10

export const EXT_KEY_USAGE_NETSCAPE_SERVER_GATED_CRYPTO: ExtKeyUsage = 11

export const EXT_KEY_USAGE_MICROSOFT_COMMERCIAL_CODE_SIGNING: ExtKeyUsage = 12

export const EXT_KEY_USAGE_MICROSOFT_KERNEL_CODE_SIGNING: ExtKeyUsage = 13

// ext_key_usage_oi_ds contains the mapping between an ExtKeyUsage and its OID.
let ext_key_usage_oi_ds: [struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier }] = [
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_ANY, oid: oid_ext_key_usage_any },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_SERVER_AUTH, oid: oid_ext_key_usage_server_auth },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_CLIENT_AUTH, oid: oid_ext_key_usage_client_auth },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_CODE_SIGNING, oid: oid_ext_key_usage_code_signing },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_EMAIL_PROTECTION, oid: oid_ext_key_usage_email_protection },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_IPSEC_END_SYSTEM, oid: oid_ext_key_usage_ipsec_end_system },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_IPSEC_TUNNEL, oid: oid_ext_key_usage_ipsec_tunnel },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_IPSEC_USER, oid: oid_ext_key_usage_ipsec_user },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_TIME_STAMPING, oid: oid_ext_key_usage_time_stamping },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_OCSP_SIGNING, oid: oid_ext_key_usage_ocsp_signing },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_MICROSOFT_SERVER_GATED_CRYPTO, oid: oid_ext_key_usage_microsoft_server_gated_crypto },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_NETSCAPE_SERVER_GATED_CRYPTO, oid: oid_ext_key_usage_netscape_server_gated_crypto },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_MICROSOFT_COMMERCIAL_CODE_SIGNING, oid: oid_ext_key_usage_microsoft_commercial_code_signing },
    struct { ext_key_usage: ExtKeyUsage, oid: asn1::ObjectIdentifier } { ext_key_usage: EXT_KEY_USAGE_MICROSOFT_KERNEL_CODE_SIGNING, oid: oid_ext_key_usage_microsoft_kernel_code_signing }
]

function ext_key_usage_from_oid(oid: asn1::ObjectIdentifier) -> (ExtKeyUsage, boolean) {
    let eku: ExtKeyUsage = 0
    let ok: boolean = false
    for pair in ext_key_usage_oi_ds {
        if oid.equal(pair.oid) {
            return (pair.ext_key_usage, true)
        }
    }
    return (eku, ok)
}

function oid_from_ext_key_usage(eku: ExtKeyUsage) -> (asn1::ObjectIdentifier, boolean) {
    let oid: asn1::ObjectIdentifier = nil
    let ok: boolean = false
    for pair in ext_key_usage_oi_ds {
        if eku == pair.ext_key_usage {
            return (pair.oid, true)
        }
    }
    return (oid, ok)
}

// ExtKeyUsage.oid returns the ASN.1 object identifier of the EKU.
export function (eku: ExtKeyUsage).oid() -> OID {
    let (asn1_oid, ok) = oid_from_ext_key_usage(eku)
    if not ok {
        panic("x509: internal error: known ExtKeyUsage has no OID")
    }
    let (oid, err) = oid_from_asn1_oid(asn1_oid)
    if err != nil {
        panic("x509: internal error: known ExtKeyUsage has invalid OID")
    }
    return oid
}

// A Certificate represents an X.509 certificate.
export struct Certificate {
    export raw: [byte],
    export raw_tbs_certificate: [byte],
    export raw_subject_public_key_info: [byte],
    export raw_subject: [byte],
    export raw_issuer: [byte],
    export raw_signature_algorithm: [byte],
    export signature: [byte],
    export signature_algorithm: SignatureAlgorithm,
    export public_key_algorithm: PublicKeyAlgorithm,
    export public_key: any,
    export version: integer,
    export serial_number: &big::Int,
    export issuer: pkix::Name,
    export subject: pkix::Name,
    export not_before: time::Time,
    export not_after: time::Time,
    export key_usage: KeyUsage,
    export extensions: [pkix::Extension],
    export extra_extensions: [pkix::Extension],
    export unhandled_critical_extensions: [asn1::ObjectIdentifier],
    export ext_key_usage: [ExtKeyUsage],
    export unknown_ext_key_usage: [asn1::ObjectIdentifier],
    export basic_constraints_valid: boolean,
    export is_ca: boolean,
    export max_path_len: integer,
    export max_path_len_zero: boolean,
    export subject_key_id: [byte],
    export authority_key_id: [byte],
    export ocsp_server: [string],
    export issuing_certificate_url: [string],
    export dns_names: [string],
    export email_addresses: [string],
    export ip_addresses: [net::IP],
    export ur_is: [&url::URL],
    export permitted_dns_domains_critical: boolean,
    export permitted_dns_domains: [string],
    export excluded_dns_domains: [string],
    export permitted_ip_ranges: [&net::IPNet],
    export excluded_ip_ranges: [&net::IPNet],
    export permitted_email_addresses: [string],
    export excluded_email_addresses: [string],
    export permitted_uri_domains: [string],
    export excluded_uri_domains: [string],
    export crl_distribution_points: [string],
    export policy_identifiers: [asn1::ObjectIdentifier],
    export policies: [OID],
    export inhibit_any_policy: integer,
    export inhibit_any_policy_zero: boolean,
    export inhibit_policy_mapping: integer,
    export inhibit_policy_mapping_zero: boolean,
    export require_explicit_policy: integer,
    export require_explicit_policy_zero: boolean,
    export policy_mappings: [PolicyMapping],
}

// PolicyMapping represents a policy mapping entry in the policyMappings extension.
export struct PolicyMapping {
    export issuer_domain_policy: OID,
    export subject_domain_policy: OID,
}

// err_unsupported_algorithm results from attempting to perform an operation that
// involves algorithms that are not currently implemented.
export let err_unsupported_algorithm = errors::new("x509: cannot verify signature: algorithm unimplemented")

// An InsecureAlgorithmError indicates that the `SignatureAlgorithm` used to
// generate the signature is not secure, and the signature has been rejected.
export type InsecureAlgorithmError = SignatureAlgorithm

export function (e: InsecureAlgorithmError).error() -> string {
    return fmt::sprintf("x509: cannot verify signature: insecure algorithm %v", e as SignatureAlgorithm)
}

// ConstraintViolationError results when a requested usage is not permitted by
// a certificate. For example: checking a signature when the public key isn't a
// certificate signing key.
export struct ConstraintViolationError {}

export function (ConstraintViolationError).error() -> string {
    return "x509: invalid signature: parent certificate cannot sign this kind of certificate"
}

export function (c: &Certificate).equal(other: &Certificate) -> boolean {
    if c == nil or other == nil {
        return c == other
    }
    return bytes::equal(c.raw, other.raw)
}

function (c: &Certificate).has_san_extension() -> boolean {
    return oid_in_extensions(oid_extension_subject_alt_name, c.extensions)
}

// Certificate.check_signature_from verifies that the signature on c is a valid signature from parent.
// This is a low-level API that performs very limited checks, and not a full
// path verifier. Most users should use `Certificate.verify` instead.
export function (c: &Certificate).check_signature_from(parent: &Certificate) -> Error {
    if (parent.version == 3 and not parent.basic_constraints_valid) or (parent.basic_constraints_valid and not parent.is_ca) {
        return ConstraintViolationError {}
    }
    if parent.key_usage != 0 and parent.key_usage & KEY_USAGE_CERT_SIGN == 0 {
        return ConstraintViolationError {}
    }
    if parent.public_key_algorithm == UNKNOWN_PUBLIC_KEY_ALGORITHM {
        return err_unsupported_algorithm
    }
    return check_signature(c.signature_algorithm, c.raw_tbs_certificate, c.signature, parent.public_key, false)
}

// Certificate.check_signature verifies that signature is a valid signature over signed from
// c's public key.
// This is a low-level API that performs no validity checks on the certificate.
// `MD5_WITH_RSA` signatures are rejected, while `SHA1_WITH_RSA` and `ECDSA_WITH_SHA1`
// signatures are currently accepted.
export function (c: &Certificate).check_signature(algo: SignatureAlgorithm, signed: [byte], signature: [byte]) -> Error {
    return check_signature(algo, signed, signature, c.public_key, true)
}

function (c: &Certificate).has_name_constraints() -> boolean {
    return oid_in_extensions(oid_extension_name_constraints, c.extensions)
}

function (c: &Certificate).get_san_extension() -> [byte] {
    for e in c.extensions {
        if e.id.equal(oid_extension_subject_alt_name) {
            return e.value
        }
    }
    return nil
}

function signature_public_key_algo_mismatch_error(expected_pub_key_algo: PublicKeyAlgorithm, pub_key: any) -> Error {
    return fmt::errorf("x509: signature algorithm specifies an %s public key, but have public key of type %T", expected_pub_key_algo.string(), pub_key)
}

function signature_mldsa_parameters_mismatch_error(expected_sig_algo: SignatureAlgorithm, mutable pub_key: &mldsa::PublicKey) -> Error {
    return fmt::errorf("x509: signature algorithm specifies an ML-DSA public key with %s parameters, but have a public key with %s parameters", expected_sig_algo, pub_key.parameters())
}

// check_signature verifies that signature is a valid signature over signed from
// a crypto.PublicKey.
function check_signature(algo: SignatureAlgorithm, mutable signed: [byte], signature: [byte], public_key: crypto::PublicKey, allow_sha1: boolean) -> Error {
    let err: Error = nil
    let mutable hash_type: crypto::Hash = 0
    let mutable pub_key_algo: PublicKeyAlgorithm = 0
    for details in signature_algorithm_details {
        if details.algo == algo {
            hash_type = details.hash
            pub_key_algo = details.pub_key_algo
            break
        }
    }
    when hash_type is {
        (0 as crypto::Hash) => {
            if pub_key_algo != ED25519 and pub_key_algo != MLDSA {
                return err_unsupported_algorithm
            }
        }
        crypto::MD5 => {
            return algo as InsecureAlgorithmError
        }
        crypto::SHA1 => {
            if not allow_sha1 {
                return algo as InsecureAlgorithmError
            }
            {
                if not hash_type.available() {
                    return err_unsupported_algorithm
                }
                let h = hash_type.new()
                h.write(signed)
                signed = h.sum(nil)
            }
        }
        _ => {
            if not hash_type.available() {
                return err_unsupported_algorithm
            }
            let h = hash_type.new()
            h.write(signed)
            signed = h.sum(nil)
        }
    }
    when public_key is {
        &rsa::PublicKey as pub => {
            if pub_key_algo != RSA {
                return signature_public_key_algo_mismatch_error(pub_key_algo, pub)
            }
            if algo.is_rsapss() {
                return rsa::verify_pss(pub, hash_type, signed, signature, &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH })
            } else {
                return rsa::verify_pkcs1v15(pub, hash_type, signed, signature)
            }
        }
        &ecdsa::PublicKey as pub => {
            if pub_key_algo != ECDSA {
                return signature_public_key_algo_mismatch_error(pub_key_algo, pub)
            }
            if not ecdsa::verify_asn1(pub, signed, signature) {
                return errors::new("x509: ECDSA verification failure")
            }
            return err
        }
        ed25519::PublicKey as pub => {
            if pub_key_algo != ED25519 {
                return signature_public_key_algo_mismatch_error(pub_key_algo, pub)
            }
            if not ed25519::verify(pub, signed, signature) {
                return errors::new("x509: Ed25519 verification failure")
            }
            return err
        }
        &mldsa::PublicKey as pub => {
            if pub_key_algo != MLDSA {
                return signature_public_key_algo_mismatch_error(pub_key_algo, pub)
            }
            when pub.parameters() is {
                mldsa::mldsa44() => {
                    if algo != MLDSA44 {
                        return signature_mldsa_parameters_mismatch_error(algo, pub)
                    }
                }
                mldsa::mldsa65() => {
                    if algo != MLDSA65 {
                        return signature_mldsa_parameters_mismatch_error(algo, pub)
                    }
                }
                mldsa::mldsa87() => {
                    if algo != MLDSA87 {
                        return signature_mldsa_parameters_mismatch_error(algo, pub)
                    }
                }
                _ => {
                    return fmt::errorf("x509: unknown ML-DSA parameters: %s", pub.parameters())
                }
            }
            {
                let err = mldsa::verify(pub, signed, signature, nil)
                if err != nil {
                    return fmt::errorf("x509: ML-DSA verification failure: %w", err)
                }
            }
            return err
        }
    }
    return err_unsupported_algorithm
}

// Certificate.check_crl_signature checks that the signature in crl is from c.
// Deprecated: Use `RevocationList.check_signature_from` instead.
export function (mutable c: &Certificate).check_crl_signature(crl: &pkix::CertificateList) -> Error {
    let algo = get_signature_algorithm_from_ai(crl.signature_algorithm)
    return c.check_signature(algo, crl.tbs_cert_list.raw, crl.signature_value.right_align())
}

export struct UnhandledCriticalExtension {}

export function (h: UnhandledCriticalExtension).error() -> string {
    return "x509: unhandled critical extension"
}

struct BasicConstraints {
    export is_ca: boolean `asn1:"optional"`,
    export max_path_len: integer `asn1:"optional,default:-1"`,
}

// RFC 5280 4.2.1.4
struct PolicyInformation {
    export policy: asn1::ObjectIdentifier,
}

const NAME_TYPE_EMAIL = 1

const NAME_TYPE_DNS = 2

const NAME_TYPE_URI = 6

const NAME_TYPE_IP = 7

// RFC 5280, 4.2.2.1
struct AuthorityInfoAccess {
    export method: asn1::ObjectIdentifier,
    export location: asn1::RawValue,
}

// RFC 5280, 4.2.1.14
struct DistributionPoint {
    export distribution_point: DistributionPointName `asn1:"optional,tag:0"`,
    export reason: asn1::BitString `asn1:"optional,tag:1"`,
    export crl_issuer: asn1::RawValue `asn1:"optional,tag:2"`,
}

struct DistributionPointName {
    export full_name: [asn1::RawValue] `asn1:"optional,tag:0"`,
    export relative_name: pkix::RDNSequence `asn1:"optional,tag:1"`,
}

function reverse_bits_in_a_byte(in: byte) -> byte {
    let b1 = (in >> 4) | (in << 4)
    let b2 = ((b1 >> 2) & 0x33) | ((b1 << 2) & 0xcc)
    let b3 = ((b2 >> 1) & 0x55) | ((b2 << 1) & 0xaa)
    return b3
}

// asn1_bit_length returns the bit-length of bitString by considering the
// most-significant bit in a byte to be the "first" bit. This convention
// matches ASN.1, but differs from almost everything else.
function asn1_bit_length(bit_string: [byte]) -> integer {
    let mutable bit_len = bit_string.length() * 8
    for i in 0..<bit_string.length() {
        let b = bit_string[bit_string.length() - i - 1]
        {
            let mutable bit = 0 as uint
            while bit < 8 {
                if (b >> bit) & 1 == 1 {
                    return bit_len
                }
                bit_len -= 1
                bit += 1
            }
        }
    }
    return 0
}

let oid_extension_subject_key_id = [2, 5, 29, 14]

let oid_extension_key_usage = [2, 5, 29, 15]

let oid_extension_extended_key_usage = [2, 5, 29, 37]

let oid_extension_authority_key_id = [2, 5, 29, 35]

let oid_extension_basic_constraints = [2, 5, 29, 19]

let oid_extension_subject_alt_name = [2, 5, 29, 17]

let oid_extension_certificate_policies = [2, 5, 29, 32]

let oid_extension_name_constraints = [2, 5, 29, 30]

let oid_extension_crl_distribution_points = [2, 5, 29, 31]

let oid_extension_authority_info_access = [1, 3, 6, 1, 5, 5, 7, 1, 1]

let oid_extension_crl_number = [2, 5, 29, 20]

let oid_extension_reason_code = [2, 5, 29, 21]

let oid_authority_info_access_ocsp = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 48, 1 }

let oid_authority_info_access_issuers = asn1::ObjectIdentifier { 1, 3, 6, 1, 5, 5, 7, 48, 2 }

// oid_in_extensions reports whether an extension with the given oid exists in
// extensions.
function oid_in_extensions(oid: asn1::ObjectIdentifier, extensions: [pkix::Extension]) -> boolean {
    for e in extensions {
        if e.id.equal(oid) {
            return true
        }
    }
    return false
}

// marshal_sa_ns marshals a list of addresses into a the contents of an X.509
// SubjectAlternativeName extension.
function marshal_sa_ns(dns_names: [string], email_addresses: [string], ip_addresses: [net::IP], uris: [&url::URL]) -> ([byte], Error) {
    let mutable raw_values: [asn1::RawValue] = nil
    for name in dns_names {
        {
            let err = is_ia5_string(name)
            if err != nil {
                return (nil, err)
            }
        }
        raw_values = raw_values.appending(asn1::RawValue { tag: NAME_TYPE_DNS, class: 2, bytes: name as [byte] })
    }
    for email in email_addresses {
        {
            let err = is_ia5_string(email)
            if err != nil {
                return (nil, err)
            }
        }
        raw_values = raw_values.appending(asn1::RawValue { tag: NAME_TYPE_EMAIL, class: 2, bytes: email as [byte] })
    }
    for raw_ip in ip_addresses {
        let mutable ip = raw_ip.to4()
        if ip == nil {
            ip = raw_ip
        }
        raw_values = raw_values.appending(asn1::RawValue { tag: NAME_TYPE_IP, class: 2, bytes: ip })
    }
    for uri in uris {
        let uri_str = uri.string()
        {
            let err = is_ia5_string(uri_str)
            if err != nil {
                return (nil, err)
            }
        }
        raw_values = raw_values.appending(asn1::RawValue { tag: NAME_TYPE_URI, class: 2, bytes: uri_str as [byte] })
    }
    return asn1::marshal(raw_values)
}

function is_ia5_string(s: string) -> Error {
    for r in s {
        if r > unicode::MAX_ASCII {
            return fmt::errorf("x509: %q cannot be encoded as an IA5String", s)
        }
    }
    return nil
}

let mutable x509usepolicies = godebug::new("x509usepolicies")

function build_cert_extensions(template: &Certificate, subject_is_empty: boolean, authority_key_id: [byte], subject_key_id: [byte]) -> ([pkix::Extension], Error) {
    let mutable ret: [pkix::Extension] = nil
    let mutable err: Error = nil
    ret = ([pkix::Extension])::with_length(10)
    let mutable n = 0
    if template.key_usage != 0 and not oid_in_extensions(oid_extension_key_usage, template.extra_extensions) {
        (ret[n], err) = marshal_key_usage(template.key_usage)
        if err != nil {
            return (nil, err)
        }
        n += 1
    }
    if (template.ext_key_usage.length() > 0 or template.unknown_ext_key_usage.length() > 0) and not oid_in_extensions(oid_extension_extended_key_usage, template.extra_extensions) {
        (ret[n], err) = marshal_ext_key_usage(template.ext_key_usage, template.unknown_ext_key_usage)
        if err != nil {
            return (nil, err)
        }
        n += 1
    }
    if template.basic_constraints_valid and not oid_in_extensions(oid_extension_basic_constraints, template.extra_extensions) {
        (ret[n], err) = marshal_basic_constraints(template.is_ca, template.max_path_len, template.max_path_len_zero)
        if err != nil {
            return (nil, err)
        }
        n += 1
    }
    if subject_key_id.length() > 0 and not oid_in_extensions(oid_extension_subject_key_id, template.extra_extensions) {
        ret[n].id = oid_extension_subject_key_id
        (ret[n].value, err) = asn1::marshal(subject_key_id)
        if err != nil {
            return (ret, err)
        }
        n += 1
    }
    if authority_key_id.length() > 0 and not oid_in_extensions(oid_extension_authority_key_id, template.extra_extensions) {
        ret[n].id = oid_extension_authority_key_id
        (ret[n].value, err) = asn1::marshal(AuthKeyId { id: authority_key_id })
        if err != nil {
            return (ret, err)
        }
        n += 1
    }
    if (template.ocsp_server.length() > 0 or template.issuing_certificate_url.length() > 0) and not oid_in_extensions(oid_extension_authority_info_access, template.extra_extensions) {
        ret[n].id = oid_extension_authority_info_access
        let mutable aia_values: [AuthorityInfoAccess] = nil
        for name in template.ocsp_server {
            aia_values = aia_values.appending(AuthorityInfoAccess { method: oid_authority_info_access_ocsp, location: asn1::RawValue { tag: 6, class: 2, bytes: name as [byte] } })
        }
        for name in template.issuing_certificate_url {
            aia_values = aia_values.appending(AuthorityInfoAccess { method: oid_authority_info_access_issuers, location: asn1::RawValue { tag: 6, class: 2, bytes: name as [byte] } })
        }
        (ret[n].value, err) = asn1::marshal(aia_values)
        if err != nil {
            return (ret, err)
        }
        n += 1
    }
    if (template.dns_names.length() > 0 or template.email_addresses.length() > 0 or template.ip_addresses.length() > 0 or template.ur_is.length() > 0) and not oid_in_extensions(oid_extension_subject_alt_name, template.extra_extensions) {
        ret[n].id = oid_extension_subject_alt_name
        ret[n].critical = subject_is_empty
        (ret[n].value, err) = marshal_sa_ns(template.dns_names, template.email_addresses, template.ip_addresses, template.ur_is)
        if err != nil {
            return (ret, err)
        }
        n += 1
    }
    let use_policies = x509usepolicies.value() != "0"
    if ((not use_policies and template.policy_identifiers.length() > 0) or (use_policies and template.policies.length() > 0)) and not oid_in_extensions(oid_extension_certificate_policies, template.extra_extensions) {
        (ret[n], err) = marshal_certificate_policies(template.policies, template.policy_identifiers)
        if err != nil {
            return (nil, err)
        }
        n += 1
    }
    if (template.permitted_dns_domains.length() > 0 or template.excluded_dns_domains.length() > 0 or template.permitted_ip_ranges.length() > 0 or template.excluded_ip_ranges.length() > 0 or template.permitted_email_addresses.length() > 0 or template.excluded_email_addresses.length() > 0 or template.permitted_uri_domains.length() > 0 or template.excluded_uri_domains.length() > 0) and not oid_in_extensions(oid_extension_name_constraints, template.extra_extensions) {
        ret[n].id = oid_extension_name_constraints
        ret[n].critical = template.permitted_dns_domains_critical
        let ip_and_mask = function(ip_net: &net::IPNet) -> ([byte], Error) {
            let masked_ip = ip_net.ip.mask(ip_net.mask)
            if masked_ip.length() == net::I_PV6LEN and masked_ip.to4() != nil {
                return (nil, errors::new("x509: IP constraint contained IPv4-mapped IPv6 address with a IPv6 mask"))
            }
            let mutable ip_and_mask = ([byte])::with_capacity(masked_ip.length() + ip_net.mask.length())
            ip_and_mask = ip_and_mask.extend(masked_ip)
            ip_and_mask = ip_and_mask.extend(ip_net.mask)
            return (ip_and_mask, nil)
        }
        let serialise_constraints = function(dns: [string], ips: [&net::IPNet], emails: [string], uri_domains: [string]) -> ([byte], Error) {
            let mutable err: Error = nil
            let mutable b = cryptobyte::Builder {}
            for name in dns {
                {
                    err = is_ia5_string(name)
                    if err != nil {
                        return (nil, err)
                    }
                }
                b.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable b: &cryptobyte::Builder) {
                    b.add_asn1((2 as cryptobyte_asn1::Tag).context_specific(), function(mutable b: &cryptobyte::Builder) {
                        b.add_bytes(name as [byte])
                    })
                })
            }
            for ip_net in ips {
                let (encoded_ip_net, err) = ip_and_mask(ip_net)
                if err != nil {
                    return (nil, err)
                }
                b.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable b: &cryptobyte::Builder) {
                    b.add_asn1((7 as cryptobyte_asn1::Tag).context_specific(), function(mutable b: &cryptobyte::Builder) {
                        b.add_bytes(encoded_ip_net)
                    })
                })
            }
            for email in emails {
                {
                    err = is_ia5_string(email)
                    if err != nil {
                        return (nil, err)
                    }
                }
                b.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable b: &cryptobyte::Builder) {
                    b.add_asn1((1 as cryptobyte_asn1::Tag).context_specific(), function(mutable b: &cryptobyte::Builder) {
                        b.add_bytes(email as [byte])
                    })
                })
            }
            for uri_domain in uri_domains {
                {
                    err = is_ia5_string(uri_domain)
                    if err != nil {
                        return (nil, err)
                    }
                }
                b.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable b: &cryptobyte::Builder) {
                    b.add_asn1((6 as cryptobyte_asn1::Tag).context_specific(), function(mutable b: &cryptobyte::Builder) {
                        b.add_bytes(uri_domain as [byte])
                    })
                })
            }
            return b.bytes()
        }
        let (permitted, mutable err) = serialise_constraints(template.permitted_dns_domains, template.permitted_ip_ranges, template.permitted_email_addresses, template.permitted_uri_domains)
        if err != nil {
            return (nil, err)
        }
        let (excluded, _re_0_1) = serialise_constraints(template.excluded_dns_domains, template.excluded_ip_ranges, template.excluded_email_addresses, template.excluded_uri_domains)
        err = _re_0_1
        if err != nil {
            return (nil, err)
        }
        let mutable b = cryptobyte::Builder {}
        b.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable b: &cryptobyte::Builder) {
            if permitted.length() > 0 {
                b.add_asn1((0 as cryptobyte_asn1::Tag).context_specific().constructed(), function(mutable b: &cryptobyte::Builder) {
                    b.add_bytes(permitted)
                })
            }
            if excluded.length() > 0 {
                b.add_asn1((1 as cryptobyte_asn1::Tag).context_specific().constructed(), function(mutable b: &cryptobyte::Builder) {
                    b.add_bytes(excluded)
                })
            }
        })
        (ret[n].value, err) = b.bytes()
        if err != nil {
            return (nil, err)
        }
        n += 1
    }
    if template.crl_distribution_points.length() > 0 and not oid_in_extensions(oid_extension_crl_distribution_points, template.extra_extensions) {
        ret[n].id = oid_extension_crl_distribution_points
        let mutable crl_dp: [DistributionPoint] = nil
        for name in template.crl_distribution_points {
            let dp = DistributionPoint { distribution_point: DistributionPointName { full_name: [asn1::RawValue { tag: 6, class: 2, bytes: name as [byte] }] } }
            crl_dp = crl_dp.appending(dp)
        }
        (ret[n].value, err) = asn1::marshal(crl_dp)
        if err != nil {
            return (ret, err)
        }
        n += 1
    }
    return (ret[..<n].extend(template.extra_extensions), nil)
}

function marshal_key_usage(ku: KeyUsage) -> (pkix::Extension, Error) {
    let mutable ext = pkix::Extension { id: oid_extension_key_usage, critical: true }
    let mutable a: [byte; 2] = ([byte; 2])::zero()
    a[0] = reverse_bits_in_a_byte(ku as byte)
    a[1] = reverse_bits_in_a_byte((ku >> 8) as byte)
    let mutable l = 1
    if a[1] != 0 {
        l = 2
    }
    let bit_string = a[..<l]
    let mutable err: Error = nil
    (ext.value, err) = asn1::marshal(asn1::BitString { bytes: bit_string, bit_length: asn1_bit_length(bit_string) })
    return (ext, err)
}

function marshal_ext_key_usage(ext_usages: [ExtKeyUsage], unknown_usages: [asn1::ObjectIdentifier]) -> (pkix::Extension, Error) {
    let mutable ext = pkix::Extension { id: oid_extension_extended_key_usage }
    let mutable oids = ([asn1::ObjectIdentifier])::with_length(ext_usages.length() + unknown_usages.length())
    for (i, u) in ext_usages {
        {
            let (oid, ok) = oid_from_ext_key_usage(u)
            if ok {
                oids[i] = oid
            } else {
                return (ext, errors::new("x509: unknown extended key usage"))
            }
        }
    }
    oids[ext_usages.length()..].copy_from(unknown_usages)
    let mutable err: Error = nil
    (ext.value, err) = asn1::marshal(oids)
    return (ext, err)
}

function marshal_basic_constraints(is_ca: boolean, mutable max_path_len: integer, max_path_len_zero: boolean) -> (pkix::Extension, Error) {
    let mutable ext = pkix::Extension { id: oid_extension_basic_constraints, critical: true }
    if max_path_len == 0 and not max_path_len_zero {
        max_path_len = -1
    }
    let mutable err: Error = nil
    (ext.value, err) = asn1::marshal(BasicConstraints { is_ca: is_ca, max_path_len: max_path_len })
    return (ext, err)
}

function marshal_certificate_policies(policies: [OID], policy_identifiers: [asn1::ObjectIdentifier]) -> (pkix::Extension, Error) {
    let mutable ext = pkix::Extension { id: oid_extension_certificate_policies }
    let mutable b = cryptobyte::new_builder(([byte])::with_capacity(128))
    b.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable child: &cryptobyte::Builder) {
        if x509usepolicies.value() != "0" {
            x509usepolicies.inc_non_default()
            for v in policies {
                child.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable child: &cryptobyte::Builder) {
                    child.add_asn1(cryptobyte_asn1::OBJECT_IDENTIFIER, function(mutable child: &cryptobyte::Builder) {
                        if v.der.length() == 0 {
                            child.set_error(errors::new("invalid policy object identifier"))
                            return
                        }
                        child.add_bytes(v.der)
                    })
                })
            }
        } else {
            for v in policy_identifiers {
                child.add_asn1(cryptobyte_asn1::SEQUENCE, function(mutable child: &cryptobyte::Builder) {
                    child.add_asn1_object_identifier(v)
                })
            }
        }
    })
    let mutable err: Error = nil
    (ext.value, err) = b.bytes()
    return (ext, err)
}

function build_csr_extensions(template: &CertificateRequest) -> ([pkix::Extension], Error) {
    let mutable ret: [pkix::Extension] = nil
    if (template.dns_names.length() > 0 or template.email_addresses.length() > 0 or template.ip_addresses.length() > 0 or template.ur_is.length() > 0) and not oid_in_extensions(oid_extension_subject_alt_name, template.extra_extensions) {
        let (san_bytes, err) = marshal_sa_ns(template.dns_names, template.email_addresses, template.ip_addresses, template.ur_is)
        if err != nil {
            return (nil, err)
        }
        ret = ret.appending(pkix::Extension { id: oid_extension_subject_alt_name, value: san_bytes })
    }
    return (ret.extend(template.extra_extensions), nil)
}

function subject_bytes(cert: &Certificate) -> ([byte], Error) {
    if cert.raw_subject.length() > 0 {
        return (cert.raw_subject, nil)
    }
    return asn1::marshal(cert.subject.to_rdn_sequence())
}

// signing_params_for_key returns the signature algorithm and its Algorithm
// Identifier to use for signing, based on the key type. If sigAlgo is not zero
// then it overrides the default.
function signing_params_for_key(key: crypto::Signer, mutable sig_algo: SignatureAlgorithm) -> (SignatureAlgorithm, pkix::AlgorithmIdentifier, Error) {
    let ai = pkix::AlgorithmIdentifier {}
    let mutable pub_type: PublicKeyAlgorithm = 0
    let mutable default_algo: SignatureAlgorithm = 0
    when key.public() is {
        &rsa::PublicKey => {
            pub_type = RSA
            default_algo = SHA256_WITH_RSA
        }
        &ecdsa::PublicKey as pub => {
            pub_type = ECDSA
            when pub.curve is {
                elliptic::p224() | elliptic::p256() => {
                    default_algo = ECDSA_WITH_SHA256
                }
                elliptic::p384() => {
                    default_algo = ECDSA_WITH_SHA384
                }
                elliptic::p521() => {
                    default_algo = ECDSA_WITH_SHA512
                }
                _ => {
                    return (0, ai, errors::new("x509: unsupported elliptic curve"))
                }
            }
        }
        ed25519::PublicKey => {
            pub_type = ED25519
            default_algo = PURE_ED25519
        }
        &mldsa::PublicKey as pub => {
            pub_type = MLDSA
            when pub.parameters() is {
                mldsa::mldsa44() => {
                    default_algo = MLDSA44
                }
                mldsa::mldsa65() => {
                    default_algo = MLDSA65
                }
                mldsa::mldsa87() => {
                    default_algo = MLDSA87
                }
                _ => {
                    return (0, ai, fmt::errorf("x509: unsupported ML-DSA parameters: %s", pub.parameters()))
                }
            }
        }
        _ => {
            return (0, ai, errors::new("x509: only RSA, ECDSA, ML-DSA and Ed25519 keys supported"))
        }
    }
    if sig_algo == 0 {
        sig_algo = default_algo
    }
    for details in signature_algorithm_details {
        if details.algo == sig_algo {
            if details.pub_key_algo != pub_type {
                return (0, ai, errors::new("x509: requested SignatureAlgorithm does not match private key type"))
            }
            if pub_type == MLDSA and sig_algo != default_algo {
                return (0, ai, errors::new("x509: requested SignatureAlgorithm does not match ML-DSA parameters"))
            }
            if details.hash == crypto::MD5 {
                return (0, ai, errors::new("x509: signing with MD5 is not supported"))
            }
            return (sig_algo, pkix::AlgorithmIdentifier { algorithm: details.oid, parameters: details.params }, nil)
        }
    }
    return (0, ai, errors::new("x509: unknown SignatureAlgorithm"))
}

function sign_tbs(tbs: [byte], key: crypto::Signer, sig_alg: SignatureAlgorithm, rand: io::Reader) -> ([byte], Error) {
    let hash_func = sig_alg.hash_func()
    let mutable signer_opts: crypto::SignerOpts = hash_func
    if sig_alg.is_rsapss() {
        signer_opts = &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH, hash: hash_func }
    }
    let (signature, err) = crypto::sign_message(key, rand, tbs, signer_opts)
    if err != nil {
        return (nil, err)
    }
    {
        let err = check_signature(sig_alg, tbs, signature, key.public(), true)
        if err != nil {
            return (nil, fmt::errorf("x509: signature returned by signer is invalid: %w", err))
        }
    }
    return (signature, nil)
}

// empty_asn1_subject is the ASN.1 DER encoding of an empty Subject, which is
// just an empty SEQUENCE.
let empty_asn1_subject: [byte] = [0x30, 0]

// create_certificate creates a new X.509 v3 certificate based on a template.
// The following members of template are currently used:
// - AuthorityKeyId
// - BasicConstraintsValid
// - CRLDistributionPoints
// - DNSNames
// - EmailAddresses
// - ExcludedDNSDomains
// - ExcludedEmailAddresses
// - ExcludedIPRanges
// - ExcludedURIDomains
// - ExtKeyUsage
// - ExtraExtensions
// - IPAddresses
// - IsCA
// - IssuingCertificateURL
// - KeyUsage
// - MaxPathLen
// - MaxPathLenZero
// - NotAfter
// - NotBefore
// - OCSPServer
// - PermittedDNSDomains
// - PermittedDNSDomainsCritical
// - PermittedEmailAddresses
// - PermittedIPRanges
// - PermittedURIDomains
// - PolicyIdentifiers (see note below)
// - Policies (see note below)
// - SerialNumber
// - SignatureAlgorithm
// - Subject
// - SubjectKeyId
// - URIs
// - UnknownExtKeyUsage
// The certificate is signed by parent. If parent is equal to template then the
// certificate is self-signed. The parameter pub is the public key of the
// certificate to be generated and priv is the private key of the signer.
// The returned slice is the certificate in DER encoding.
// The currently supported key types are *rsa.PublicKey, *ecdsa.PublicKey,
// ed25519.PublicKey, and *mldsa.PublicKey. pub must be a supported key type,
// and priv must be a crypto.Signer or crypto.MessageSigner with a supported
// public key.
// The AuthorityKeyId will be taken from the SubjectKeyId of parent, if any,
// unless the resulting certificate is self-signed. Otherwise the value from
// template will be used.
// If SubjectKeyId from template is empty and the template is a CA, SubjectKeyId
// will be generated from the hash of the public key.
// If template.SerialNumber is nil, a serial number will be generated which
// conforms to RFC 5280, Section 4.1.2.2 using entropy from rand.
// The PolicyIdentifier and Policies fields can both be used to marshal certificate
// policy OIDs. By default, only the Policies is marshaled, but if the
// GODEBUG setting "x509usepolicies" has the value "0", the PolicyIdentifiers field will
// be marshaled instead of the Policies field. This changed in Go 1.24. The Policies field can
// be used to marshal policy OIDs which have components that are larger than 31
// bits.
// IP addresses in IPAddresses which are in their IPv4-mapped IPv6 form will always be encoded
// in their IPv4 form.
export function create_certificate(rand: io::Reader, template: &Certificate, parent: &Certificate, pub: any, priv: any) -> ([byte], Error) {
    let (key, ok) = try_as<crypto::Signer>(priv)
    if not ok {
        return (nil, errors::new("x509: certificate private key does not implement crypto.Signer"))
    }
    let mutable serial_number = template.serial_number
    if serial_number == nil {
        let mutable serial_bytes = ([byte])::with_length(20)
        {
            let (_, err) = io::read_full(rand, serial_bytes)
            if err != nil {
                return (nil, err)
            }
        }
        serial_bytes[0] &= 0b0111_1111
        serial_number = (&big::Int {}).set_bytes(serial_bytes)
    }
    if serial_number.sign() == -1 {
        return (nil, errors::new("x509: serial number must be positive"))
    }
    if template.basic_constraints_valid and template.max_path_len < -1 {
        return (nil, errors::new("x509: invalid MaxPathLen, must be greater or equal to -1"))
    }
    if template.basic_constraints_valid and not template.is_ca and template.max_path_len != -1 and (template.max_path_len != 0 or template.max_path_len_zero) {
        return (nil, errors::new("x509: only CAs are allowed to specify MaxPathLen"))
    }
    let (signature_algorithm, algorithm_identifier, mutable err) = signing_params_for_key(key, template.signature_algorithm)
    if err != nil {
        return (nil, err)
    }
    let (public_key_bytes, public_key_algorithm, _re_1_2) = marshal_public_key(pub)
    err = _re_1_2
    if err != nil {
        return (nil, err)
    }
    if get_public_key_algorithm_from_oid(public_key_algorithm.algorithm) == UNKNOWN_PUBLIC_KEY_ALGORITHM {
        return (nil, fmt::errorf("x509: unsupported public key type: %T", pub))
    }
    let (asn1_issuer, _re_2_1) = subject_bytes(parent)
    err = _re_2_1
    if err != nil {
        return (nil, err)
    }
    let (asn1_subject, _re_3_1) = subject_bytes(template)
    err = _re_3_1
    if err != nil {
        return (nil, err)
    }
    let mutable authority_key_id = template.authority_key_id
    if not bytes::equal(asn1_issuer, asn1_subject) and parent.subject_key_id.length() > 0 {
        authority_key_id = parent.subject_key_id
    }
    let mutable subject_key_id = template.subject_key_id
    if subject_key_id.length() == 0 and template.is_ca {
        if x509sha256skid.value() == "0" {
            x509sha256skid.inc_non_default()
            let h = sha1::sum(public_key_bytes)
            subject_key_id = h[..]
        } else {
            let h = sha256::sum256(public_key_bytes)
            subject_key_id = h[..<20]
        }
    }
    // Check that the signer's public key matches the private key, if available.
    interface PrivateKey {
        function equal(_: crypto::PublicKey) -> boolean
    }
    {
        let (priv_pub, ok) = try_as<PrivateKey>(key.public())
        if not ok {
            return (nil, errors::new("x509: internal error: supported public key does not implement Equal"))
        } else if parent.public_key != nil and not priv_pub.equal(parent.public_key) {
            return (nil, errors::new("x509: provided PrivateKey doesn't match parent's PublicKey"))
        }
    }
    let (extensions, _re_4_1) = build_cert_extensions(template, bytes::equal(asn1_subject, empty_asn1_subject), authority_key_id, subject_key_id)
    err = _re_4_1
    if err != nil {
        return (nil, err)
    }
    let encoded_public_key = asn1::BitString { bit_length: public_key_bytes.length() * 8, bytes: public_key_bytes }
    let mutable c = TbsCertificate {
        version: 2,
        serial_number: serial_number,
        signature_algorithm: algorithm_identifier,
        issuer: asn1::RawValue { full_bytes: asn1_issuer },
        validity: Validity { not_before: template.not_before.utc(), not_after: template.not_after.utc() },
        subject: asn1::RawValue { full_bytes: asn1_subject },
        public_key: PublicKeyInfo { raw: nil, algorithm: public_key_algorithm, public_key: encoded_public_key },
        extensions: extensions,
    }
    let (tbs_cert_contents, _re_5_1) = asn1::marshal(c)
    err = _re_5_1
    if err != nil {
        return (nil, err)
    }
    c.raw = tbs_cert_contents
    let (signature, _re_6_1) = sign_tbs(tbs_cert_contents, key, signature_algorithm, rand)
    err = _re_6_1
    if err != nil {
        return (nil, err)
    }
    return asn1::marshal(Certificate_inner { tbs_certificate: c, signature_algorithm: algorithm_identifier, signature_value: asn1::BitString { bytes: signature, bit_length: signature.length() * 8 } })
}

let mutable x509sha256skid = godebug::new("x509sha256skid")

// pem_crl_prefix is the magic string that indicates that we have a PEM encoded
// CRL.
let pem_crl_prefix = "-----BEGIN X509 CRL" as [byte]

// pem_type is the type of a PEM encoded CRL.
let pem_type = "X509 CRL"

// parse_crl parses a CRL from the given bytes. It's often the case that PEM
// encoded CRLs will appear where they should be DER encoded, so this function
// will transparently handle PEM encoding as long as there isn't any leading
// garbage.
// Deprecated: Use `parse_revocation_list` instead.
export function parse_crl(mutable crl_bytes: [byte]) -> (&pkix::CertificateList, Error) {
    if bytes::has_prefix(crl_bytes, pem_crl_prefix) {
        let (block, _) = pem::decode(crl_bytes)
        if block != nil and block.type == pem_type {
            crl_bytes = block.bytes
        }
    }
    return parse_dercrl(crl_bytes)
}

// parse_dercrl parses a DER encoded CRL from the given bytes.
// Deprecated: Use `parse_revocation_list` instead.
export function parse_dercrl(der_bytes: [byte]) -> (&pkix::CertificateList, Error) {
    let cert_list = &pkix::CertificateList {}
    {
        let (rest, err) = asn1::unmarshal(der_bytes, cert_list)
        if err != nil {
            return (nil, err)
        } else if rest.length() != 0 {
            return (nil, errors::new("x509: trailing data after CRL"))
        }
    }
    return (cert_list, nil)
}

// Certificate.create_crl returns a DER encoded CRL, signed by this Certificate, that
// contains the given list of revoked certificates.
// Deprecated: this method does not generate an RFC 5280 conformant X.509 v2 CRL.
// To generate a standards compliant CRL, use `create_revocation_list` instead.
export function (c: &Certificate).create_crl(rand: io::Reader, priv: any, revoked_certs: [pkix::RevokedCertificate], now: time::Time, expiry: time::Time) -> ([byte], Error) {
    let mutable err: Error = nil
    let (key, ok) = try_as<crypto::Signer>(priv)
    if not ok {
        return (nil, errors::new("x509: certificate private key does not implement crypto.Signer"))
    }
    let (signature_algorithm, algorithm_identifier, _re_7_2) = signing_params_for_key(key, 0)
    err = _re_7_2
    if err != nil {
        return (nil, err)
    }
    let mutable revoked_certs_utc = ([pkix::RevokedCertificate])::with_length(revoked_certs.length())
    for (i, rc) in revoked_certs {
        rc.revocation_time = rc.revocation_time.utc()
        revoked_certs_utc[i] = rc
    }
    let mutable tbs_cert_list = pkix::TBSCertificateList {
        version: 1,
        signature: algorithm_identifier,
        issuer: c.subject.to_rdn_sequence(),
        this_update: now.utc(),
        next_update: expiry.utc(),
        revoked_certificates: revoked_certs_utc,
    }
    if c.subject_key_id.length() > 0 {
        let mutable aki = pkix::Extension {}
        aki.id = oid_extension_authority_key_id
        (aki.value, err) = asn1::marshal(AuthKeyId { id: c.subject_key_id })
        if err != nil {
            return (nil, err)
        }
        tbs_cert_list.extensions = tbs_cert_list.extensions.appending(aki)
    }
    let (tbs_cert_list_contents, _re_8_1) = asn1::marshal(tbs_cert_list)
    err = _re_8_1
    if err != nil {
        return (nil, err)
    }
    tbs_cert_list.raw = tbs_cert_list_contents
    let (signature, _re_9_1) = sign_tbs(tbs_cert_list_contents, key, signature_algorithm, rand)
    err = _re_9_1
    if err != nil {
        return (nil, err)
    }
    return asn1::marshal(pkix::CertificateList { tbs_cert_list: tbs_cert_list, signature_algorithm: algorithm_identifier, signature_value: asn1::BitString { bytes: signature, bit_length: signature.length() * 8 } })
}

// CertificateRequest represents a PKCS #10, certificate signature request.
export struct CertificateRequest {
    export raw: [byte],
    export raw_tbs_certificate_request: [byte],
    export raw_subject_public_key_info: [byte],
    export raw_subject: [byte],
    export raw_signature_algorithm: [byte],
    export version: integer,
    export signature: [byte],
    export signature_algorithm: SignatureAlgorithm,
    export public_key_algorithm: PublicKeyAlgorithm,
    export public_key: any,
    export subject: pkix::Name,
    export attributes: [pkix::AttributeTypeAndValueSET],
    export extensions: [pkix::Extension],
    export extra_extensions: [pkix::Extension],
    export dns_names: [string],
    export email_addresses: [string],
    export ip_addresses: [net::IP],
    export ur_is: [&url::URL],
}

struct TbsCertificateRequest {
    export raw: asn1::RawContent,
    export version: integer,
    export subject: asn1::RawValue,
    export public_key: PublicKeyInfo,
    export raw_attributes: [asn1::RawValue] `asn1:"tag:0"`,
}

struct CertificateRequest_inner {
    export raw: asn1::RawContent,
    export tbscsr: TbsCertificateRequest,
    export signature_algorithm: struct { export raw: asn1::RawContent, export algorithm: asn1::ObjectIdentifier, export parameters: asn1::RawValue `asn1:"optional"` },
    export signature_value: asn1::BitString,
}

// oid_extension_request is a PKCS #9 OBJECT IDENTIFIER that indicates requested
// extensions in a CSR.
let oid_extension_request = asn1::ObjectIdentifier { 1, 2, 840, 113549, 1, 9, 14 }

// new_raw_attributes converts AttributeTypeAndValueSETs from a template
// CertificateRequest's Attributes into tbsCertificateRequest RawAttributes.
function new_raw_attributes(attributes: [pkix::AttributeTypeAndValueSET]) -> ([asn1::RawValue], Error) {
    let mutable raw_attributes: [asn1::RawValue] = nil
    let (b, mutable err) = asn1::marshal(attributes)
    if err != nil {
        return (nil, err)
    }
    let (rest, _re_10_1) = asn1::unmarshal(b, &raw_attributes)
    err = _re_10_1
    if err != nil {
        return (nil, err)
    }
    if rest.length() != 0 {
        return (nil, errors::new("x509: failed to unmarshal raw CSR Attributes"))
    }
    return (raw_attributes, nil)
}

// parse_raw_attributes Unmarshals RawAttributes into AttributeTypeAndValueSETs.
function parse_raw_attributes(raw_attributes: [asn1::RawValue]) -> [pkix::AttributeTypeAndValueSET] {
    let mutable attributes: [pkix::AttributeTypeAndValueSET] = nil
    for raw_attr in raw_attributes {
        let mutable attr = pkix::AttributeTypeAndValueSET {}
        let (rest, err) = asn1::unmarshal(raw_attr.full_bytes, &attr)
        if err == nil and rest.length() == 0 {
            attributes = attributes.appending(attr)
        }
    }
    return attributes
}

// parse_csr_extensions parses the attributes from a CSR and extracts any
// requested extensions.
function parse_csr_extensions(raw_attributes: [asn1::RawValue]) -> ([pkix::Extension], Error) {
    // Pkcs10Attribute reflects the Attribute structure from RFC 2986, Section 4.1.
    struct Pkcs10Attribute {
        export id: asn1::ObjectIdentifier,
        export values: [asn1::RawValue] `asn1:"set"`,
    }
    let mutable ret: [pkix::Extension] = nil
    let mutable requested_exts = ({string: boolean})::new()
    for raw_attr in raw_attributes {
        let mutable attr = Pkcs10Attribute {}
        {
            let (rest, err) = asn1::unmarshal(raw_attr.full_bytes, &attr)
            if err != nil or rest.length() != 0 or attr.values.length() == 0 {
                continue
            }
        }
        if not attr.id.equal(oid_extension_request) {
            continue
        }
        let mutable extensions: [pkix::Extension] = nil
        {
            let (_, err) = asn1::unmarshal(attr.values[0].full_bytes, &extensions)
            if err != nil {
                return (nil, err)
            }
        }
        for ext in extensions {
            let oid_str = ext.id.string()
            if requested_exts[oid_str] {
                return (nil, errors::new("x509: certificate request contains duplicate requested extensions"))
            }
            requested_exts[oid_str] = true
        }
        ret = ret.extend(extensions)
    }
    return (ret, nil)
}

// create_certificate_request creates a new certificate request based on a
// template. The following members of template are used:
// - SignatureAlgorithm
// - Subject
// - DNSNames
// - EmailAddresses
// - IPAddresses
// - URIs
// - ExtraExtensions
// - Attributes (deprecated)
// priv is the private key to sign the CSR with, and the corresponding public
// key will be included in the CSR. It must implement crypto.Signer or
// crypto.MessageSigner and its Public() method must return a *rsa.PublicKey or
// a *ecdsa.PublicKey or a ed25519.PublicKey or a *mldsa.PublicKey.
// (A *rsa.PrivateKey, *ecdsa.PrivateKey or ed25519.PrivateKey or
// *mldsa.PrivateKey satisfies this.)
// The returned slice is the certificate request in DER encoding.
export function create_certificate_request(rand: io::Reader, template: &CertificateRequest, priv: any) -> ([byte], Error) {
    let mutable err: Error = nil
    let (key, ok) = try_as<crypto::Signer>(priv)
    if not ok {
        return (nil, errors::new("x509: certificate private key does not implement crypto.Signer"))
    }
    let (signature_algorithm, algorithm_identifier, _re_11_2) = signing_params_for_key(key, template.signature_algorithm)
    err = _re_11_2
    if err != nil {
        return (nil, err)
    }
    let mutable public_key_bytes: [byte] = nil
    let mutable public_key_algorithm = pkix::AlgorithmIdentifier {}
    (public_key_bytes, public_key_algorithm, err) = marshal_public_key(key.public())
    if err != nil {
        return (nil, err)
    }
    let (extensions, _re_12_1) = build_csr_extensions(template)
    err = _re_12_1
    if err != nil {
        return (nil, err)
    }
    let mutable attributes = ([pkix::AttributeTypeAndValueSET])::with_capacity(template.attributes.length())
    for attr in template.attributes {
        let values = ([[pkix::AttributeTypeAndValue]])::with_length(attr.value.length())
        values.copy_from(attr.value)
        attributes = attributes.appending(pkix::AttributeTypeAndValueSET { type: attr.type, value: values })
    }
    let mutable extensions_appended = false
    if extensions.length() > 0 {
        for atv_set in attributes {
            if not atv_set.type.equal(oid_extension_request) or atv_set.value.length() == 0 {
                continue
            }
            let mutable specified_extensions = ({string: boolean})::new()
            for atvs in atv_set.value {
                for atv in atvs {
                    specified_extensions[atv.type.string()] = true
                }
            }
            let mutable new_value = ([pkix::AttributeTypeAndValue])::with_capacity(atv_set.value[0].length() + extensions.length())
            new_value = new_value.extend(atv_set.value[0])
            for e in extensions {
                if specified_extensions[e.id.string()] {
                    continue
                }
                new_value = new_value.appending(pkix::AttributeTypeAndValue { type: e.id, value: e.value })
            }
            atv_set.value[0] = new_value
            extensions_appended = true
            break
        }
    }
    let (mutable raw_attributes, _re_13_1) = new_raw_attributes(attributes)
    err = _re_13_1
    if err != nil {
        return (nil, err)
    }
    if extensions.length() > 0 and not extensions_appended {
        let attr = struct { export type: asn1::ObjectIdentifier, export value: [[pkix::Extension]] `asn1:"set"` } { type: oid_extension_request, value: [extensions] }
        let (b, err) = asn1::marshal(attr)
        if err != nil {
            return (nil, errors::new("x509: failed to serialise extensions attribute: " + err.error()))
        }
        let mutable raw_value = asn1::RawValue {}
        {
            let (_, err) = asn1::unmarshal(b, &raw_value)
            if err != nil {
                return (nil, err)
            }
        }
        raw_attributes = raw_attributes.appending(raw_value)
    }
    let mutable asn1_subject = template.raw_subject
    if asn1_subject.length() == 0 {
        (asn1_subject, err) = asn1::marshal(template.subject.to_rdn_sequence())
        if err != nil {
            return (nil, err)
        }
    }
    let mutable tbs_csr = TbsCertificateRequest {
        version: 0,
        subject: asn1::RawValue { full_bytes: asn1_subject },
        public_key: PublicKeyInfo { algorithm: public_key_algorithm, public_key: asn1::BitString { bytes: public_key_bytes, bit_length: public_key_bytes.length() * 8 } },
        raw_attributes: raw_attributes,
    }
    let (tbs_csr_contents, _re_14_1) = asn1::marshal(tbs_csr)
    err = _re_14_1
    if err != nil {
        return (nil, err)
    }
    tbs_csr.raw = tbs_csr_contents
    let (signature, _re_15_1) = sign_tbs(tbs_csr_contents, key, signature_algorithm, rand)
    err = _re_15_1
    if err != nil {
        return (nil, err)
    }
    let mutable cr = CertificateRequest_inner {}
    cr.tbscsr = tbs_csr
    cr.signature_algorithm.algorithm = algorithm_identifier.algorithm
    cr.signature_algorithm.parameters = algorithm_identifier.parameters
    cr.signature_value = asn1::BitString { bytes: signature, bit_length: signature.length() * 8 }
    return asn1::marshal(cr)
}

// parse_certificate_request parses a single certificate request from the
// given ASN.1 DER data.
export function parse_certificate_request(asn1_data: [byte]) -> (&CertificateRequest, Error) {
    let mutable csr = CertificateRequest_inner {}
    let (rest, err) = asn1::unmarshal(asn1_data, &csr)
    if err != nil {
        return (nil, err)
    } else if rest.length() != 0 {
        return (nil, asn1::SyntaxError { msg: "trailing data" })
    }
    return parse_certificate_request_inner(&csr)
}

function parse_certificate_request_inner(mutable in: &CertificateRequest_inner) -> (&CertificateRequest, Error) {
    let mutable out = &CertificateRequest {
        raw: in.raw,
        raw_tbs_certificate_request: in.tbscsr.raw,
        raw_subject_public_key_info: in.tbscsr.public_key.raw,
        raw_subject: in.tbscsr.subject.full_bytes,
        raw_signature_algorithm: in.signature_algorithm.raw,
        signature: in.signature_value.right_align(),
        signature_algorithm: get_signature_algorithm_from_ai(pkix::AlgorithmIdentifier { algorithm: in.signature_algorithm.algorithm, parameters: in.signature_algorithm.parameters }),
        public_key_algorithm: get_public_key_algorithm_from_oid(in.tbscsr.public_key.algorithm.algorithm),
        version: in.tbscsr.version,
        attributes: parse_raw_attributes(in.tbscsr.raw_attributes),
    }
    let mutable err: Error = nil
    if out.public_key_algorithm != UNKNOWN_PUBLIC_KEY_ALGORITHM {
        (out.public_key, err) = parse_public_key(&in.tbscsr.public_key)
        if err != nil {
            return (nil, err)
        }
    }
    let (subject, _re_16_1) = parse_name(in.tbscsr.subject.full_bytes)
    err = _re_16_1
    if err != nil {
        return (nil, err)
    }
    out.subject.fill_from_rdn_sequence(subject)
    {
        (out.extensions, err) = parse_csr_extensions(in.tbscsr.raw_attributes)
        if err != nil {
            return (nil, err)
        }
    }
    for extension in out.extensions {
        when {
            extension.id.equal(oid_extension_subject_alt_name) => {
                (out.dns_names, out.email_addresses, out.ip_addresses, out.ur_is, err) = parse_san_extension(extension.value)
                if err != nil {
                    return (nil, err)
                }
            }
        }
    }
    return (out, nil)
}

// CertificateRequest.check_signature reports whether the signature on c is valid.
export function (c: &CertificateRequest).check_signature() -> Error {
    return check_signature(c.signature_algorithm, c.raw_tbs_certificate_request, c.signature, c.public_key, true)
}

// RevocationListEntry represents an entry in the revokedCertificates
// sequence of a CRL.
export struct RevocationListEntry {
    export raw: [byte],
    export serial_number: &big::Int,
    export revocation_time: time::Time,
    export reason_code: integer,
    export extensions: [pkix::Extension],
    export extra_extensions: [pkix::Extension],
}

// RevocationList represents a `Certificate` Revocation List (CRL) as specified
// by RFC 5280.
export struct RevocationList {
    export raw: [byte],
    export raw_tbs_revocation_list: [byte],
    export raw_issuer: [byte],
    export raw_signature_algorithm: [byte],
    export issuer: pkix::Name,
    export authority_key_id: [byte],
    export signature: [byte],
    export signature_algorithm: SignatureAlgorithm,
    export revoked_certificate_entries: [RevocationListEntry],
    export revoked_certificates: [pkix::RevokedCertificate],
    export number: &big::Int,
    export this_update: time::Time,
    export next_update: time::Time,
    export extensions: [pkix::Extension],
    export extra_extensions: [pkix::Extension],
}

// These structures reflect the ASN.1 structure of X.509 CRLs better than
// the existing crypto/x509/pkix variants do. These mirror the existing
// certificate structs in this file.
// Notably, we include issuer as an asn1.RawValue, mirroring the behavior of
// tbsCertificate and allowing raw (unparsed) subjects to be passed cleanly.
struct CertificateList {
    export tbs_cert_list: TbsCertificateList,
    export signature_algorithm: pkix::AlgorithmIdentifier,
    export signature_value: asn1::BitString,
}

struct TbsCertificateList {
    export raw: asn1::RawContent,
    export version: integer `asn1:"optional,default:0"`,
    export signature: pkix::AlgorithmIdentifier,
    export issuer: asn1::RawValue,
    export this_update: time::Time,
    export next_update: time::Time `asn1:"optional"`,
    export revoked_certificates: [pkix::RevokedCertificate] `asn1:"optional"`,
    export extensions: [pkix::Extension] `asn1:"tag:0,optional,explicit"`,
}

// create_revocation_list creates a new X.509 v2 `Certificate` Revocation List,
// according to RFC 5280, based on template.
// The CRL is signed by priv which should be a crypto.Signer or
// crypto.MessageSigner associated with the public key in the issuer
// certificate.
// The issuer may not be nil, and the crlSign bit must be set in `KeyUsage` in
// order to use it as a CRL issuer.
// The issuer distinguished name CRL field and authority key identifier
// extension are populated using the issuer certificate. issuer must have
// SubjectKeyId set.
export function create_revocation_list(rand: io::Reader, mutable template: &RevocationList, issuer: &Certificate, priv: crypto::Signer) -> ([byte], Error) {
    if template == nil {
        return (nil, errors::new("x509: template can not be nil"))
    }
    if issuer == nil {
        return (nil, errors::new("x509: issuer can not be nil"))
    }
    if issuer.key_usage & KEY_USAGE_CRL_SIGN == 0 {
        return (nil, errors::new("x509: issuer must have the crlSign key usage bit set"))
    }
    if issuer.subject_key_id.length() == 0 {
        return (nil, errors::new("x509: issuer certificate doesn't contain a subject key identifier"))
    }
    if template.next_update.before(template.this_update) {
        return (nil, errors::new("x509: template.ThisUpdate is after template.NextUpdate"))
    }
    if template.number == nil {
        return (nil, errors::new("x509: template contains nil Number field"))
    }
    let (signature_algorithm, algorithm_identifier, mutable err) = signing_params_for_key(priv, template.signature_algorithm)
    if err != nil {
        return (nil, err)
    }
    let mutable revoked_certs: [pkix::RevokedCertificate] = nil
    if template.revoked_certificates.length() > 0 and template.revoked_certificate_entries.length() == 0 {
        revoked_certs = ([pkix::RevokedCertificate])::with_length(template.revoked_certificates.length())
        for (i, rc) in template.revoked_certificates {
            rc.revocation_time = rc.revocation_time.utc()
            revoked_certs[i] = rc
        }
    } else {
        revoked_certs = ([pkix::RevokedCertificate])::with_length(template.revoked_certificate_entries.length())
        for (i, rce) in template.revoked_certificate_entries {
            if rce.serial_number == nil {
                return (nil, errors::new("x509: template contains entry with nil SerialNumber field"))
            }
            if rce.revocation_time.is_zero() {
                return (nil, errors::new("x509: template contains entry with zero RevocationTime field"))
            }
            let mutable rc = pkix::RevokedCertificate { serial_number: rce.serial_number, revocation_time: rce.revocation_time.utc() }
            let mutable exts = ([pkix::Extension])::with_capacity(rce.extra_extensions.length())
            for ext in rce.extra_extensions {
                if ext.id.equal(oid_extension_reason_code) {
                    return (nil, errors::new("x509: template contains entry with ReasonCode ExtraExtension; use ReasonCode field instead"))
                }
                exts = exts.appending(ext)
            }
            if rce.reason_code != 0 {
                let (reason_bytes, err) = asn1::marshal(rce.reason_code as asn1::Enumerated)
                if err != nil {
                    return (nil, err)
                }
                exts = exts.appending(pkix::Extension { id: oid_extension_reason_code, value: reason_bytes })
            }
            if exts.length() > 0 {
                rc.extensions = exts
            }
            revoked_certs[i] = rc
        }
    }
    let (aki, _re_17_1) = asn1::marshal(AuthKeyId { id: issuer.subject_key_id })
    err = _re_17_1
    if err != nil {
        return (nil, err)
    }
    {
        let num_bytes = template.number.bytes()
        if num_bytes.length() > 20 or (num_bytes.length() == 20 and num_bytes[0] & 0x80 != 0) {
            return (nil, errors::new("x509: CRL number exceeds 20 octets"))
        }
    }
    let (crl_num, _re_18_1) = asn1::marshal(template.number)
    err = _re_18_1
    if err != nil {
        return (nil, err)
    }
    let (issuer_subject, _re_19_1) = subject_bytes(issuer)
    err = _re_19_1
    if err != nil {
        return (nil, err)
    }
    let mutable tbs_cert_list = TbsCertificateList {
        version: 1,
        signature: algorithm_identifier,
        issuer: asn1::RawValue { full_bytes: issuer_subject },
        this_update: template.this_update.utc(),
        next_update: template.next_update.utc(),
        extensions: [pkix::Extension { id: oid_extension_authority_key_id, value: aki }, pkix::Extension { id: oid_extension_crl_number, value: crl_num }],
    }
    if revoked_certs.length() > 0 {
        tbs_cert_list.revoked_certificates = revoked_certs
    }
    if template.extra_extensions.length() > 0 {
        tbs_cert_list.extensions = tbs_cert_list.extensions.extend(template.extra_extensions)
    }
    let (tbs_cert_list_contents, _re_20_1) = asn1::marshal(tbs_cert_list)
    err = _re_20_1
    if err != nil {
        return (nil, err)
    }
    tbs_cert_list.raw = tbs_cert_list_contents
    let (signature, _re_21_1) = sign_tbs(tbs_cert_list_contents, priv, signature_algorithm, rand)
    err = _re_21_1
    if err != nil {
        return (nil, err)
    }
    return asn1::marshal(CertificateList { tbs_cert_list: tbs_cert_list, signature_algorithm: algorithm_identifier, signature_value: asn1::BitString { bytes: signature, bit_length: signature.length() * 8 } })
}

// RevocationList.check_signature_from verifies that the signature on rl is a valid signature
// from issuer.
export function (rl: &RevocationList).check_signature_from(mutable parent: &Certificate) -> Error {
    if (parent.version == 3 and not parent.basic_constraints_valid) or (parent.basic_constraints_valid and not parent.is_ca) {
        return ConstraintViolationError {}
    }
    if parent.key_usage != 0 and parent.key_usage & KEY_USAGE_CRL_SIGN == 0 {
        return ConstraintViolationError {}
    }
    if parent.public_key_algorithm == UNKNOWN_PUBLIC_KEY_ALGORITHM {
        return err_unsupported_algorithm
    }
    return parent.check_signature(rl.signature_algorithm, rl.raw_tbs_revocation_list, rl.signature)
}
