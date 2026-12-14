// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/pkcs1v15.go
module rsa

import crypto.internal.boring
import crypto.internal.fips140.rsa
import crypto.internal.fips140only
import crypto.internal.rand
import crypto.subtle
import errors
import io

// PKCS1v15DecryptOptions is for passing options to PKCS #1 v1.5 decryption using
// the `crypto::Decrypter` interface.
// Deprecated: PKCS #1 v1.5 encryption is dangerous and should not be used.
// See [draft-irtf-cfrg-rsa-guidance-05] for more information. Use
// `encrypt_oaep` and `decrypt_oaep` instead.
// [draft-irtf-cfrg-rsa-guidance-05]: https://www.ietf.org/archive/id/draft-irtf-cfrg-rsa-guidance-05.html#name-rationale
export struct PKCS1v15DecryptOptions {
    export session_key_len: integer,
}

// encrypt_pkcs1v15 encrypts the given message with RSA and the padding
// scheme from PKCS #1 v1.5.  The message must be no longer than the
// length of the public modulus minus 11 bytes.
// The random parameter is used as a source of entropy to ensure that encrypting
// the same message twice doesn't result in the same ciphertext. Since Go 1.26,
// a secure source of random bytes is always used, and the Reader is ignored
// unless GODEBUG=cryptocustomrand=1 is set. This setting will be removed in a
// future Go release. Instead, use [testing/cryptotest.SetGlobalRandom].
// Deprecated: PKCS #1 v1.5 encryption is dangerous and should not be used.
// See [draft-irtf-cfrg-rsa-guidance-05] for more information. Use
// `encrypt_oaep` and `decrypt_oaep` instead.
// [draft-irtf-cfrg-rsa-guidance-05]: https://www.ietf.org/archive/id/draft-irtf-cfrg-rsa-guidance-05.html#name-rationale
export function encrypt_pkcs1v15(mutable random: io::Reader, mutable pub: &PublicKey, msg: [byte]) -> ([byte], Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/rsa: use of PKCS#1 v1.5 encryption is not allowed in FIPS 140-only mode"))
    }
    {
        let err = check_public_key_size(pub)
        if err != nil {
            return (nil, err)
        }
    }
    let k = pub.size()
    if msg.length() > k - 11 {
        return (nil, err_message_too_long)
    }
    if boring::ENABLED and rand::is_default_reader(random) {
        let (bkey, err) = boring_public_key(pub)
        if err != nil {
            return (nil, err)
        }
        return boring::encrypt_rsapkcs1(bkey, msg)
    }
    boring::unreachable_except_tests()
    random = rand::custom_reader(random)
    let mutable em = ([byte])::with_length(k)
    em[1] = 2
    let ps = em[2..<em.length() - msg.length() - 1]
    let mm = em[em.length() - msg.length()..]
    let mutable err = non_zero_random_bytes(ps, random)
    if err != nil {
        return (nil, err)
    }
    em[em.length() - msg.length() - 1] = 0
    mm.copy_from(msg)
    if boring::ENABLED {
        let mutable bkey: &boring::PublicKeyRSA = nil
        (bkey, err) = boring_public_key(pub)
        if err != nil {
            return (nil, err)
        }
        return boring::encrypt_rsa_no_padding(bkey, em)
    }
    let mutable fk: &rsa::PublicKey = nil
    (fk, err) = fips_public_key(pub)
    if err != nil {
        return (nil, err)
    }
    return rsa::encrypt(fk, em)
}

// decrypt_pkcs1v15 decrypts a plaintext using RSA and the padding scheme from
// PKCS #1 v1.5. The random parameter is legacy and ignored, and it can be nil.
// Deprecated: PKCS #1 v1.5 encryption is dangerous and should not be used.
// Whether this function returns an error or not discloses secret information.
// If an attacker can cause this function to run repeatedly and learn whether
// each instance returned an error then they can decrypt and forge signatures as
// if they had the private key. See [draft-irtf-cfrg-rsa-guidance-05] for more
// information. Use `encrypt_oaep` and `decrypt_oaep` instead.
// [draft-irtf-cfrg-rsa-guidance-05]: https://www.ietf.org/archive/id/draft-irtf-cfrg-rsa-guidance-05.html#name-rationale
export function decrypt_pkcs1v15(random: io::Reader, mutable priv: &PrivateKey, ciphertext: [byte]) -> ([byte], Error) {
    {
        let err = check_public_key_size(&priv.public_key)
        if err != nil {
            return (nil, err)
        }
    }
    if boring::ENABLED and priv.public_key.n.bit_len() >= 1024 {
        let (bkey, mutable err) = boring_private_key(priv)
        if err != nil {
            return (nil, err)
        }
        let mutable out: [byte] = nil
        (out, err) = boring::decrypt_rsapkcs1(bkey, ciphertext)
        if err != nil {
            return (nil, err_decryption)
        }
        return (out, nil)
    }
    let (valid, out, index, err) = decrypt_pkcs1v15_inner(priv, ciphertext)
    if err != nil {
        return (nil, err)
    }
    if valid == 0 {
        return (nil, err_decryption)
    }
    return (out[index..], nil)
}

// decrypt_pkcs1v15_session_key decrypts a session key using RSA and the padding
// scheme from PKCS #1 v1.5. The random parameter is legacy and ignored, and it
// can be nil.
// DecryptPKCS1v15SessionKey returns an error if the ciphertext is the wrong
// length or if the ciphertext is greater than the public modulus. Otherwise, no
// error is returned. If the padding is valid, the resulting plaintext message
// is copied into key. Otherwise, key is unchanged. These alternatives occur in
// constant time. It is intended that the user of this function generate a
// random session key beforehand and continue the protocol with the resulting
// value.
// Note that if the session key is too small then it may be possible for an
// attacker to brute-force it. If they can do that then they can learn whether a
// random value was used (because it'll be different for the same ciphertext)
// and thus whether the padding was correct. This also defeats the point of this
// function. Using at least a 16-byte key will protect against this attack.
// This method implements protections against Bleichenbacher chosen ciphertext
// attacks [0] described in RFC 3218 Section 2.3.2 [1]. While these protections
// make a Bleichenbacher attack significantly more difficult, the protections
// are only effective if the rest of the protocol which uses
// DecryptPKCS1v15SessionKey is designed with these considerations in mind. In
// particular, if any subsequent operations which use the decrypted session key
// leak any information about the key (e.g. whether it is a static or random
// key) then the mitigations are defeated. This method must be used extremely
// carefully, and typically should only be used when absolutely necessary for
// compatibility with an existing protocol (such as TLS) that is designed with
// these properties in mind.
// - [0] “Chosen Ciphertext Attacks Against Protocols Based on the RSA Encryption
// Standard PKCS #1”, Daniel Bleichenbacher, Advances in Cryptology (Crypto '98)
// - [1] RFC 3218, Preventing the Million Message Attack on CMS,
// https://www.rfc-editor.org/rfc/rfc3218.html
// Deprecated: PKCS #1 v1.5 encryption is dangerous and should not be used. The
// protections implemented by this function are limited and fragile, as
// explained above. See [draft-irtf-cfrg-rsa-guidance-05] for more information.
// Use `encrypt_oaep` and `decrypt_oaep` instead.
// [draft-irtf-cfrg-rsa-guidance-05]: https://www.ietf.org/archive/id/draft-irtf-cfrg-rsa-guidance-05.html#name-rationale
export function decrypt_pkcs1v15_session_key(random: io::Reader, mutable priv: &PrivateKey, ciphertext: [byte], key: [byte]) -> Error {
    {
        let err = check_public_key_size(&priv.public_key)
        if err != nil {
            return err
        }
    }
    let k = priv.public_key.size()
    if k - (key.length() + 3 + 8) < 0 {
        return err_decryption
    }
    let (mutable valid, em, index, err) = decrypt_pkcs1v15_inner(priv, ciphertext)
    if err != nil {
        return err
    }
    if em.length() != k {
        return err_decryption
    }
    valid &= subtle::constant_time_eq((em.length() - index) as int32, key.length() as int32)
    subtle::constant_time_copy(valid, key, em[em.length() - key.length()..])
    return nil
}

// decrypt_pkcs1v15_inner decrypts ciphertext using priv. It returns one or zero in
// valid that indicates whether the plaintext was correctly structured.
// In either case, the plaintext is returned in em so that it may be read
// independently of whether it was valid in order to maintain constant memory
// access patterns. If the plaintext was valid then index contains the index of
// the original message in em, to allow constant time padding removal.
function decrypt_pkcs1v15_inner(mutable priv: &PrivateKey, ciphertext: [byte]) -> (integer, [byte], integer, Error) {
    let mutable valid: integer = 0
    let mutable em: [byte] = nil
    let mutable index: integer = 0
    let mutable err: Error = nil
    if fips140only::enforced() {
        return (0, nil, 0, errors::new("crypto/rsa: use of PKCS#1 v1.5 encryption is not allowed in FIPS 140-only mode"))
    }
    let k = priv.public_key.size()
    if k < 11 {
        err = err_decryption
        return (0, nil, 0, err)
    }
    if boring::ENABLED and priv.public_key.n.bit_len() >= 1024 {
        let mutable bkey: &boring::PrivateKeyRSA = nil
        (bkey, err) = boring_private_key(priv)
        if err != nil {
            return (0, nil, 0, err)
        }
        (em, err) = boring::decrypt_rsa_no_padding(bkey, ciphertext)
        if err != nil {
            return (0, nil, 0, err_decryption)
        }
    } else {
        let (fk, mutable err) = fips_private_key(priv)
        if err != nil {
            return (0, nil, 0, err)
        }
        (em, err) = rsa::decrypt_without_check(fk, ciphertext)
        if err != nil {
            return (0, nil, 0, err_decryption)
        }
    }
    let first_byte_is_zero = subtle::constant_time_byte_eq(em[0], 0)
    let second_byte_is_two = subtle::constant_time_byte_eq(em[1], 2)
    let mutable looking_for_index = 1
    {
        let mutable i = 2
        while i < em.length() {
            let equals0 = subtle::constant_time_byte_eq(em[i], 0)
            index = subtle::constant_time_select(looking_for_index & equals0, i, index)
            looking_for_index = subtle::constant_time_select(equals0, 0, looking_for_index)
            i += 1
        }
    }
    let valid_ps = subtle::constant_time_less_or_eq(2 + 8, index)
    valid = first_byte_is_zero & second_byte_is_two & (~looking_for_index & 1) & valid_ps
    index = subtle::constant_time_select(valid, index + 1, 0)
    return (valid, em, index, nil)
}

// non_zero_random_bytes fills the given slice with non-zero random octets.
function non_zero_random_bytes(mutable s: [byte], random: io::Reader) -> Error {
    let mutable err: Error = nil
    (_, err) = io::read_full(random, s)
    if err != nil {
        return err
    }
    {
        let mutable i = 0
        while i < s.length() {
            while s[i] == 0 {
                (_, err) = io::read_full(random, s[i..<i + 1])
                if err != nil {
                    return err
                }
                s[i] ^= 0x42
            }
            i += 1
        }
    }
    return err
}
