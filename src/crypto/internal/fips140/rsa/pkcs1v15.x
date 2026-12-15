// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/internal/fips140/rsa/pkcs1v15.x
module rsa

import bytes
import crypto.internal.fips140
import errors

// These are ASN1 DER structures:
// DigestInfo ::= SEQUENCE {
// digestAlgorithm AlgorithmIdentifier,
// digest OCTET STRING
// }
// For performance, we don't use the generic ASN1 encoder. Rather, we
// precompute a prefix of the digest value that makes a valid ASN1 DER string
// with the correct contents.
// For any new entry, also add the size to `hash_size`, and if applicable, add
// the hash name to `check_approved_hash_name`.
let hash_prefixes: {string: [byte]} = {
    "MD5": [
        0x30, 0x20, 0x30, 0x0c, 0x06, 0x08, 0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x02, 0x05, 0x05,
        0x00, 0x04, 0x10
    ],
    "SHA-1": [0x30, 0x21, 0x30, 0x09, 0x06, 0x05, 0x2b, 0x0e, 0x03, 0x02, 0x1a, 0x05, 0x00, 0x04, 0x14],
    "SHA-224": [
        0x30, 0x2d, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x04,
        0x05, 0x00, 0x04, 0x1c
    ],
    "SHA-256": [
        0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x01,
        0x05, 0x00, 0x04, 0x20
    ],
    "SHA-384": [
        0x30, 0x41, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x02,
        0x05, 0x00, 0x04, 0x30
    ],
    "SHA-512": [
        0x30, 0x51, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x03,
        0x05, 0x00, 0x04, 0x40
    ],
    "SHA-512/224": [
        0x30, 0x2d, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x05,
        0x05, 0x00, 0x04, 0x1C
    ],
    "SHA-512/256": [
        0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x06,
        0x05, 0x00, 0x04, 0x20
    ],
    "SHA3-224": [
        0x30, 0x2d, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x07,
        0x05, 0x00, 0x04, 0x1C
    ],
    "SHA3-256": [
        0x30, 0x31, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x08,
        0x05, 0x00, 0x04, 0x20
    ],
    "SHA3-384": [
        0x30, 0x41, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x09,
        0x05, 0x00, 0x04, 0x30
    ],
    "SHA3-512": [
        0x30, 0x51, 0x30, 0x0d, 0x06, 0x09, 0x60, 0x86, 0x48, 0x01, 0x65, 0x03, 0x04, 0x02, 0x0a,
        0x05, 0x00, 0x04, 0x40
    ],
    "MD5+SHA1": ([byte])::with_length(0),
    "RIPEMD-160": [0x30, 0x20, 0x30, 0x08, 0x06, 0x06, 0x28, 0xcf, 0x06, 0x03, 0x00, 0x31, 0x04, 0x14],
}

// sign_pkcs1v15 calculates an RSASSA-PKCS1-v1.5 signature.
// hash is the name of the hash function as returned by [crypto.Hash.String]
// or the empty string to indicate that the message is signed directly.
export function sign_pkcs1v15(priv: &PrivateKey, hash: string, hashed: [byte]) -> ([byte], Error) {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash_name(hash)
    return sign_pkcs1v15_inner(priv, hash, hashed)
}

function sign_pkcs1v15_inner(mutable priv: &PrivateKey, hash: string, hashed: [byte]) -> ([byte], Error) {
    let (em, err) = pkcs1v15_construct_em(&priv.pub, hash, hashed)
    if err != nil {
        return (nil, err)
    }
    return decrypt(priv, em, WITH_CHECK)
}

function pkcs1v15_construct_em(mutable pub: &PublicKey, hash: string, hashed: [byte]) -> ([byte], Error) {
    let mutable prefix: [byte] = nil
    if hash != "" {
        let mutable ok: boolean = false
        (prefix, ok) = hash_prefixes[hash]
        if not ok {
            return (nil, errors::new("crypto/rsa: unsupported hash function"))
        }
        if hashed.length() != hash_size(hash) {
            return (nil, errors::new("crypto/rsa: hashed message length does not match hash function"))
        }
    }
    let k = pub.size()
    if k < prefix.length() + hashed.length() + 2 + 8 + 1 {
        return (nil, err_message_too_long)
    }
    let mutable em = ([byte])::with_length(k)
    em[1] = 1
    {
        let mutable i = 2
        while i < k - prefix.length() - hashed.length() - 1 {
            em[i] = 0xff
            i += 1
        }
    }
    em[k - prefix.length() - hashed.length()..].copy_from(prefix)
    em[k - hashed.length()..].copy_from(hashed)
    return (em, nil)
}

// verify_pkcs1v15 verifies an RSASSA-PKCS1-v1.5 signature.
// hash is the name of the hash function as returned by [crypto.Hash.String]
// or the empty string to indicate that the message is signed directly.
export function verify_pkcs1v15(pub: &PublicKey, hash: string, hashed: [byte], sig: [byte]) -> Error {
    fips_self_test()
    fips140::record_approved()
    check_approved_hash_name(hash)
    return verify_pkcs1v15_inner(pub, hash, hashed, sig)
}

function verify_pkcs1v15_inner(mutable pub: &PublicKey, hash: string, hashed: [byte], sig: [byte]) -> Error {
    {
        let (fips_approved, err) = check_public_key(pub)
        if err != nil {
            return err
        } else if not fips_approved {
            fips140::record_non_approved()
        }
    }
    if pub.size() != sig.length() {
        return err_verification
    }
    let (em, mutable err) = encrypt_inner(pub, sig)
    if err != nil {
        return err_verification
    }
    let (expected, _re_0_1) = pkcs1v15_construct_em(pub, hash, hashed)
    err = _re_0_1
    if err != nil {
        return err_verification
    }
    if not bytes::equal(em, expected) {
        return err_verification
    }
    return nil
}

function hash_size(hash: string) -> integer {
    when hash is {
        "MD5" => {
            return 16
        }
        "SHA-1" | "RIPEMD-160" => {
            return 20
        }
        "SHA-224" | "SHA-512/224" | "SHA3-224" => {
            return 28
        }
        "SHA-256" | "SHA-512/256" | "SHA3-256" => {
            return 32
        }
        "SHA-384" | "SHA3-384" => {
            return 48
        }
        "SHA-512" | "SHA3-512" => {
            return 64
        }
        "MD5+SHA1" => {
            return 36
        }
        _ => {
            return -1
        }
    }
}

function check_approved_hash_name(hash: string) {
    when hash is {
        "SHA-224" | "SHA-256" | "SHA-384" | "SHA-512" | "SHA-512/224" | "SHA-512/256" | "SHA3-224" | "SHA3-256" | "SHA3-384" | "SHA3-512" => {
        }
        _ => {
            fips140::record_non_approved()
        }
    }
}
