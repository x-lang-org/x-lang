// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/fips.go
module rsa

import crypto
import crypto.internal.boring
import crypto.internal.fips140.rsa
import crypto.internal.fips140hash
import crypto.internal.fips140only
import crypto.internal.rand
import errors
import hash
import io

// PSS_SALT_LENGTH_AUTO causes the salt in a PSS signature to be as large
// as possible when signing, and to be auto-detected when verifying.
// When signing in FIPS 140-3 mode, the salt length is capped at the length
// of the hash function used in the signature.
export const PSS_SALT_LENGTH_AUTO = 0

// PSS_SALT_LENGTH_EQUALS_HASH causes the salt length to equal the length
// of the hash used in the signature.
export const PSS_SALT_LENGTH_EQUALS_HASH = -1

// PSSOptions contains options for creating and verifying PSS signatures.
export struct PSSOptions {
    export salt_length: integer,
    export hash: crypto::Hash,
}

// PSSOptions.hash_func returns opts.Hash so that `PSSOptions` implements `crypto::SignerOpts`.
export function (opts: &PSSOptions).hash_func() -> crypto::Hash {
    return opts.hash
}

function (opts: &PSSOptions).salt_length_inner() -> integer {
    if opts == nil {
        return PSS_SALT_LENGTH_AUTO
    }
    return opts.salt_length
}

// sign_pss calculates the signature of digest using PSS.
// digest must be the result of hashing the input message using the given hash
// function. The opts argument may be nil, in which case sensible defaults are
// used. If opts.Hash is set, it overrides hash.
// The signature is randomized depending on the message, key, and salt size,
// using bytes from random. Most applications should use [crypto/rand.Reader] as
// random.
export function sign_pss(random: io::Reader, mutable priv: &PrivateKey, mutable hash: crypto::Hash, digest: [byte], mutable opts: &PSSOptions) -> ([byte], Error) {
    {
        let err = check_public_key_size(&priv.public_key)
        if err != nil {
            return (nil, err)
        }
    }
    if opts != nil and opts.hash != 0 {
        hash = opts.hash
    }
    if boring::ENABLED and rand::is_default_reader(random) and priv.public_key.n.bit_len() >= 1024 {
        let (bkey, err) = boring_private_key(priv)
        if err != nil {
            return (nil, err)
        }
        return boring::sign_rsapss(bkey, hash, digest, opts.salt_length_inner())
    }
    if priv.public_key.n.bit_len() >= 1024 {
        boring::unreachable_except_tests()
    }
    if not hash.available() {
        return (nil, errors::new("crypto/rsa: requested hash function unavailable: " + hash.string()))
    }
    let h = fips140hash::unwrap(hash.new())
    {
        let err = check_fips140_only_private_key(priv)
        if err != nil {
            return (nil, err)
        }
    }
    if fips140only::enforced() and not fips140only::approved_hash(h) {
        return (nil, errors::new("crypto/rsa: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode"))
    }
    if fips140only::enforced() and not fips140only::approved_random_reader(random) {
        return (nil, errors::new("crypto/rsa: only crypto/rand.Reader is allowed in FIPS 140-only mode"))
    }
    let (mutable k, mutable err) = fips_private_key(priv)
    if err != nil {
        return (nil, err)
    }
    let mutable salt_length = opts.salt_length_inner()
    if fips140only::enforced() and salt_length > h.size() {
        return (nil, errors::new("crypto/rsa: use of PSS salt longer than the hash is not allowed in FIPS 140-only mode"))
    }
    when salt_length is {
        PSS_SALT_LENGTH_AUTO => {
            (salt_length, err) = rsa::pss_max_salt_length(k.public_key(), h)
            if err != nil {
                return (nil, fips_error(err))
            }
        }
        PSS_SALT_LENGTH_EQUALS_HASH => {
            salt_length = h.size()
        }
        _ => {
            if salt_length <= 0 {
                return (nil, errors::new("crypto/rsa: invalid PSS salt length"))
            }
        }
    }
    return fips_error2(rsa::sign_pss(random, k, h, digest, salt_length))
}

// verify_pss verifies a PSS signature.
// A valid signature is indicated by returning a nil error. digest must be the
// result of hashing the input message using the given hash function. The opts
// argument may be nil, in which case sensible defaults are used. opts.Hash is
// ignored.
// The inputs are not considered confidential, and may leak through timing side
// channels, or if an attacker has control of part of the inputs.
export function verify_pss(pub: &PublicKey, hash: crypto::Hash, digest: [byte], sig: [byte], mutable opts: &PSSOptions) -> Error {
    {
        let err = check_public_key_size(pub)
        if err != nil {
            return err
        }
    }
    if boring::ENABLED {
        let (bkey, err) = boring_public_key(pub)
        if err != nil {
            return err
        }
        {
            let err = boring::verify_rsapss(bkey, hash, digest, sig, opts.salt_length_inner())
            if err != nil {
                return err_verification
            }
        }
        return nil
    }
    if not hash.available() {
        return errors::new("crypto/rsa: requested hash function unavailable: " + hash.string())
    }
    let h = fips140hash::unwrap(hash.new())
    {
        let err = check_fips140_only_public_key(pub)
        if err != nil {
            return err
        }
    }
    if fips140only::enforced() and not fips140only::approved_hash(h) {
        return errors::new("crypto/rsa: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode")
    }
    let (k, err) = fips_public_key(pub)
    if err != nil {
        return err
    }
    let salt_length = opts.salt_length_inner()
    if fips140only::enforced() and salt_length > h.size() {
        return errors::new("crypto/rsa: use of PSS salt longer than the hash is not allowed in FIPS 140-only mode")
    }
    when salt_length is {
        PSS_SALT_LENGTH_AUTO => {
            return fips_error(rsa::verify_pss(k, h, digest, sig))
        }
        PSS_SALT_LENGTH_EQUALS_HASH => {
            return fips_error(rsa::verify_pss_with_salt_length(k, h, digest, sig, h.size()))
        }
        _ => {
            return fips_error(rsa::verify_pss_with_salt_length(k, h, digest, sig, salt_length))
        }
    }
}

// encrypt_oaep encrypts the given message with RSA-OAEP.
// OAEP is parameterised by a hash function that is used as a random oracle.
// Encryption and decryption of a given message must use the same hash function
// and sha256.New() is a reasonable choice.
// The random parameter is used as a source of entropy to ensure that
// encrypting the same message twice doesn't result in the same ciphertext.
// Most applications should use [crypto/rand.Reader] as random.
// The label parameter may contain arbitrary data that will not be encrypted,
// but which gives important context to the message. For example, if a given
// public key is used to encrypt two types of messages then distinct label
// values could be used to ensure that a ciphertext for one purpose cannot be
// used for another by an attacker. If not required it can be empty.
// The message must be no longer than the length of the public modulus minus
// twice the hash length, minus a further 2.
export function encrypt_oaep(hash: hash::Hash, random: io::Reader, pub: &PublicKey, msg: [byte], label: [byte]) -> ([byte], Error) {
    return encrypt_oaep_inner(hash, hash, random, pub, msg, label)
}

// encrypt_oaep_with_options encrypts the given message with RSA-OAEP using the
// provided options.
// This function should only be used over `encrypt_oaep` when there is a need to
// specify the OAEP and MGF1 hashes separately.
// See `encrypt_oaep` for additional details.
export function encrypt_oaep_with_options(random: io::Reader, pub: &PublicKey, msg: [byte], opts: &OAEPOptions) -> ([byte], Error) {
    if not opts.hash.available() {
        return (nil, errors::new("crypto/rsa: requested hash function unavailable: " + opts.hash.string()))
    }
    if opts.mgf_hash != 0 and not opts.mgf_hash.available() {
        return (nil, errors::new("crypto/rsa: requested hash function unavailable: " + opts.mgf_hash.string()))
    }
    if opts.mgf_hash == 0 {
        return encrypt_oaep_inner(opts.hash.new(), opts.hash.new(), random, pub, msg, opts.label)
    }
    return encrypt_oaep_inner(opts.hash.new(), opts.mgf_hash.new(), random, pub, msg, opts.label)
}

function encrypt_oaep_inner(mutable hash: hash::Hash, mutable mgf_hash: hash::Hash, random: io::Reader, mutable pub: &PublicKey, msg: [byte], label: [byte]) -> ([byte], Error) {
    {
        let err = check_public_key_size(pub)
        if err != nil {
            return (nil, err)
        }
    }
    defer hash.reset()
    defer mgf_hash.reset()
    if boring::ENABLED and rand::is_default_reader(random) {
        let k = pub.size()
        if msg.length() > k - 2 * hash.size() - 2 {
            return (nil, err_message_too_long)
        }
        let (bkey, err) = boring_public_key(pub)
        if err != nil {
            return (nil, err)
        }
        return boring::encrypt_rsaoaep(hash, mgf_hash, bkey, msg, label)
    }
    boring::unreachable_except_tests()
    hash = fips140hash::unwrap(hash)
    mgf_hash = fips140hash::unwrap(mgf_hash)
    {
        let err = check_fips140_only_public_key(pub)
        if err != nil {
            return (nil, err)
        }
    }
    if fips140only::enforced() {
        if not fips140only::approved_hash(hash) or not fips140only::approved_hash(mgf_hash) {
            return (nil, errors::new("crypto/rsa: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode"))
        }
        if not fips140only::approved_random_reader(random) {
            return (nil, errors::new("crypto/rsa: only crypto/rand.Reader is allowed in FIPS 140-only mode"))
        }
    }
    let (k, err) = fips_public_key(pub)
    if err != nil {
        return (nil, err)
    }
    return fips_error2(rsa::encrypt_oaep(hash, mgf_hash, random, k, msg, label))
}

// decrypt_oaep decrypts ciphertext using RSA-OAEP.
// OAEP is parameterised by a hash function that is used as a random oracle.
// Encryption and decryption of a given message must use the same hash function
// and sha256.New() is a reasonable choice.
// The random parameter is legacy and ignored, and it can be nil.
// The label parameter must match the value given when encrypting. See
// `encrypt_oaep` for details.
export function decrypt_oaep(hash: hash::Hash, random: io::Reader, priv: &PrivateKey, ciphertext: [byte], label: [byte]) -> ([byte], Error) {
    defer hash.reset()
    return decrypt_oaep_inner(hash, hash, priv, ciphertext, label)
}

function decrypt_oaep_inner(mutable hash: hash::Hash, mutable mgf_hash: hash::Hash, mutable priv: &PrivateKey, ciphertext: [byte], label: [byte]) -> ([byte], Error) {
    {
        let err = check_public_key_size(&priv.public_key)
        if err != nil {
            return (nil, err)
        }
    }
    if boring::ENABLED and priv.public_key.n.bit_len() >= 1024 {
        let k = priv.public_key.size()
        if ciphertext.length() > k or k < hash.size() * 2 + 2 {
            return (nil, err_decryption)
        }
        let (bkey, mutable err) = boring_private_key(priv)
        if err != nil {
            return (nil, err)
        }
        let mutable out: [byte] = nil
        (out, err) = boring::decrypt_rsaoaep(hash, mgf_hash, bkey, ciphertext, label)
        if err != nil {
            return (nil, err_decryption)
        }
        return (out, nil)
    }
    hash = fips140hash::unwrap(hash)
    mgf_hash = fips140hash::unwrap(mgf_hash)
    {
        let err = check_fips140_only_private_key(priv)
        if err != nil {
            return (nil, err)
        }
    }
    if fips140only::enforced() {
        if not fips140only::approved_hash(hash) or not fips140only::approved_hash(mgf_hash) {
            return (nil, errors::new("crypto/rsa: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode"))
        }
    }
    let (k, err) = fips_private_key(priv)
    if err != nil {
        return (nil, err)
    }
    return fips_error2(rsa::decrypt_oaep(hash, mgf_hash, k, ciphertext, label))
}

// sign_pkcs1v15 calculates the signature of hashed using
// RSASSA-PKCS1-V1_5-SIGN from RSA PKCS #1 v1.5.  Note that hashed must
// be the result of hashing the input message using the given hash
// function. If hash is zero, hashed is signed directly. This isn't
// advisable except for interoperability.
// The random parameter is legacy and ignored, and it can be nil.
// This function is deterministic. Thus, if the set of possible
// messages is small, an attacker may be able to build a map from
// messages to signatures and identify the signed messages. As ever,
// signatures provide authenticity, not confidentiality.
export function sign_pkcs1v15(random: io::Reader, mutable priv: &PrivateKey, hash: crypto::Hash, hashed: [byte]) -> ([byte], Error) {
    let mutable hash_name: string = ""
    if hash != 0 as crypto::Hash {
        if hashed.length() != hash.size() {
            return (nil, errors::new("crypto/rsa: input must be hashed message"))
        }
        hash_name = hash.string()
    }
    {
        let err = check_public_key_size(&priv.public_key)
        if err != nil {
            return (nil, err)
        }
    }
    if boring::ENABLED and priv.public_key.n.bit_len() >= 1024 {
        let (bkey, err) = boring_private_key(priv)
        if err != nil {
            return (nil, err)
        }
        return boring::sign_rsapkcs1v15(bkey, hash, hashed)
    }
    {
        let err = check_fips140_only_private_key(priv)
        if err != nil {
            return (nil, err)
        }
    }
    if fips140only::enforced() {
        if not hash.available() or not fips140only::approved_hash(fips140hash::unwrap(hash.new())) {
            return (nil, errors::new("crypto/rsa: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode"))
        }
    }
    let (k, err) = fips_private_key(priv)
    if err != nil {
        return (nil, err)
    }
    return fips_error2(rsa::sign_pkcs1v15(k, hash_name, hashed))
}

// verify_pkcs1v15 verifies an RSA PKCS #1 v1.5 signature.
// hashed is the result of hashing the input message using the given hash
// function and sig is the signature. A valid signature is indicated by
// returning a nil error. If hash is zero then hashed is used directly. This
// isn't advisable except for interoperability.
// The inputs are not considered confidential, and may leak through timing side
// channels, or if an attacker has control of part of the inputs.
export function verify_pkcs1v15(pub: &PublicKey, hash: crypto::Hash, hashed: [byte], sig: [byte]) -> Error {
    let mutable hash_name: string = ""
    if hash != 0 as crypto::Hash {
        if hashed.length() != hash.size() {
            return errors::new("crypto/rsa: input must be hashed message")
        }
        hash_name = hash.string()
    }
    {
        let err = check_public_key_size(pub)
        if err != nil {
            return err
        }
    }
    if boring::ENABLED {
        let (bkey, err) = boring_public_key(pub)
        if err != nil {
            return err
        }
        {
            let err = boring::verify_rsapkcs1v15(bkey, hash, hashed, sig)
            if err != nil {
                return err_verification
            }
        }
        return nil
    }
    {
        let err = check_fips140_only_public_key(pub)
        if err != nil {
            return err
        }
    }
    if fips140only::enforced() {
        if not hash.available() or not fips140only::approved_hash(fips140hash::unwrap(hash.new())) {
            return errors::new("crypto/rsa: use of hash functions other than SHA-2 or SHA-3 is not allowed in FIPS 140-only mode")
        }
    }
    let (k, err) = fips_public_key(pub)
    if err != nil {
        return err
    }
    return fips_error(rsa::verify_pkcs1v15(k, hash_name, hashed, sig))
}

function fips_error(err: Error) -> Error {
    when err is {
        rsa::err_decryption => {
            return err_decryption
        }
        rsa::err_verification => {
            return err_verification
        }
        rsa::err_message_too_long => {
            return err_message_too_long
        }
    }
    return err
}

function fips_error2<T>(x: T, err: Error) -> (T, Error) {
    return (x, fips_error(err))
}

function check_fips140_only_public_key(mutable pub: &PublicKey) -> Error {
    if not fips140only::enforced() {
        return nil
    }
    if pub.n == nil {
        return errors::new("crypto/rsa: public key missing N")
    }
    if pub.n.bit_len() < 2048 {
        return errors::new("crypto/rsa: use of keys smaller than 2048 bits is not allowed in FIPS 140-only mode")
    }
    if pub.n.bit_len() % 2 == 1 {
        return errors::new("crypto/rsa: use of keys with odd size is not allowed in FIPS 140-only mode")
    }
    if pub.e <= 1 << 16 {
        return errors::new("crypto/rsa: use of public exponent <= 2¹⁶ is not allowed in FIPS 140-only mode")
    }
    if pub.e & 1 == 0 {
        return errors::new("crypto/rsa: use of even public exponent is not allowed in FIPS 140-only mode")
    }
    return nil
}

function check_fips140_only_private_key(mutable priv: &PrivateKey) -> Error {
    if not fips140only::enforced() {
        return nil
    }
    {
        let err = check_fips140_only_public_key(&priv.public_key)
        if err != nil {
            return err
        }
    }
    if priv.primes.length() != 2 {
        return errors::new("crypto/rsa: use of multi-prime keys is not allowed in FIPS 140-only mode")
    }
    if priv.primes[0] == nil or priv.primes[1] == nil or priv.primes[0].bit_len() != priv.primes[1].bit_len() {
        return errors::new("crypto/rsa: use of primes of different sizes is not allowed in FIPS 140-only mode")
    }
    return nil
}
