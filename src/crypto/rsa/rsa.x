// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package rsa implements RSA encryption as specified in PKCS #1 and RFC 8017.
//
// RSA is a single, fundamental operation that is used in this package to
// implement either public-key encryption or public-key signatures.
//
// The original specification for encryption and signatures with RSA is PKCS #1
// and the terms "RSA encryption" and "RSA signatures" by default refer to
// PKCS #1 version 1.5. However, that specification has flaws and new designs
// should use version 2, usually called by just OAEP and PSS, where
// possible.
//
// Two sets of interfaces are included in this package. When a more abstract
// interface isn't necessary, there are functions for encrypting/decrypting
// with v1.5/OAEP and signing/verifying with v1.5/PSS. If one needs to abstract
// over the public key primitive, the PrivateKey type implements the
// Decrypter and Signer interfaces from the crypto package.
//
// Operations involving private keys are implemented using constant-time
// algorithms, except for [GenerateKey] and for some operations involving
// deprecated multi-prime keys.
//
// # Minimum key size
//
// [GenerateKey] returns an error if a key of less than 1024 bits is requested,
// and all Sign, Verify, Encrypt, and Decrypt methods return an error if used
// with a key smaller than 1024 bits. Such keys are insecure and should not be
// used.
//
// The rsa1024min=0 GODEBUG setting suppresses this error, but we recommend
// doing so only in tests, if necessary. Tests can set this option using
// [testing.T.Setenv] or by including "//go:debug rsa1024min=0" in a *_test.go
// source file.
//
// Alternatively, see the [GenerateKey (TestKey)] example for a pregenerated
// test-only 2048-bit key.
//
// [GenerateKey (TestKey)]: https://pkg.go.dev/crypto/rsa#example-GenerateKey-TestKey

// Translated from go1.27.5 src/crypto/rsa/rsa.go
module rsa

import crypto
import crypto.internal.boring
import crypto.internal.boring.bbig
import crypto.internal.fips140.bigmod
import crypto.internal.fips140.rsa
import crypto.internal.fips140only
import crypto.internal.rand
import crypto.rand as cryptorand
import crypto.subtle
import errors
import fmt
import internal.godebug
import io
import math
import math.big

let big_one = big::new_int(1)

// A PublicKey represents the public part of an RSA key.
// The values of N and E are not considered confidential, and may leak through
// side channels, or could be mathematically derived from other public values.
export struct PublicKey {
    export n: &big::Int,
    export e: integer,
}

// PublicKey.size returns the modulus size in bytes. Raw signatures and ciphertexts
// for or by this public key will have the same size.
export function (mutable pub: &PublicKey).size() -> integer {
    return (pub.n.bit_len() + 7) / 8
}

// PublicKey.equal reports whether pub and x have the same value.
export function (pub: &PublicKey).equal(x: crypto::PublicKey) -> boolean {
    let (xx, ok) = try_as<&PublicKey>(x)
    if not ok {
        return false
    }
    return big_int_equal(pub.n, xx.n) and pub.e == xx.e
}

// OAEPOptions allows passing options to OAEP encryption and decryption
// through the `PrivateKey.decrypt` and `encrypt_oaep_with_options` functions.
export struct OAEPOptions {
    export hash: crypto::Hash,
    export mgf_hash: crypto::Hash,
    export label: [byte],
}

// A PrivateKey represents an RSA key.
// Its fields must not be modified after calling `PrivateKey.precompute`, and
// should not be used directly as big.Int values for cryptographic purposes.
export struct PrivateKey {
    export public_key: PublicKey,
    export d: &big::Int,
    export primes: [&big::Int],
    export precomputed: PrecomputedValues,
}

export function (self_recv: &PrivateKey).size() -> integer {
    return self_recv.public_key.size()
}

// PrivateKey.public returns the public key corresponding to priv.
export function (mutable priv: &PrivateKey).public() -> crypto::PublicKey {
    return &priv.public_key
}

// PrivateKey.equal reports whether priv and x have equivalent values. It ignores
// Precomputed values.
export function (mutable priv: &PrivateKey).equal(x: crypto::PrivateKey) -> boolean {
    let (mutable xx, ok) = try_as<&PrivateKey>(x)
    if not ok {
        return false
    }
    if not priv.public_key.equal(&xx.public_key) or not big_int_equal(priv.d, xx.d) {
        return false
    }
    if priv.primes.length() != xx.primes.length() {
        return false
    }
    for i in 0..<priv.primes.length() {
        if not big_int_equal(priv.primes[i], xx.primes[i]) {
            return false
        }
    }
    return true
}

// big_int_equal reports whether a and b are equal leaking only their bit length
// through timing side-channels.
function big_int_equal(mutable a: &big::Int, mutable b: &big::Int) -> boolean {
    return subtle::constant_time_compare(a.bytes(), b.bytes()) == 1
}

// PrivateKey.sign signs digest with priv, reading randomness from rand. If opts is a
// *`PSSOptions` then the PSS algorithm will be used, otherwise PKCS #1 v1.5 will
// be used. digest must be the result of hashing the input message using
// opts.HashFunc().
// This method implements `crypto::Signer`, which is an interface to support keys
// where the private part is kept in, for example, a hardware module. Common
// uses should use the Sign* functions in this package directly.
export function (priv: &PrivateKey).sign(rand: io::Reader, digest: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    {
        let (pss_opts, ok) = try_as<&PSSOptions>(opts)
        if ok {
            return sign_pss(rand, priv, pss_opts.hash, digest, pss_opts)
        }
    }
    return sign_pkcs1v15(rand, priv, opts.hash_func(), digest)
}

// PrivateKey.decrypt decrypts ciphertext with priv. If opts is nil or of type
// *`PKCS1v15DecryptOptions` then PKCS #1 v1.5 decryption is performed. Otherwise
// opts must have type *`OAEPOptions` and OAEP decryption is done.
export function (priv: &PrivateKey).decrypt(rand: io::Reader, ciphertext: [byte], opts: crypto::DecrypterOpts) -> ([byte], Error) {
    let mutable plaintext: [byte] = nil
    if opts == nil {
        return decrypt_pkcs1v15(rand, priv, ciphertext)
    }
    when opts is {
        &OAEPOptions as opts => {
            if not opts.hash.available() {
                return (nil, errors::new("rsa: requested hash function unavailable: " + opts.hash.string()))
            }
            if opts.mgf_hash != 0 and not opts.mgf_hash.available() {
                return (nil, errors::new("rsa: requested hash function unavailable: " + opts.mgf_hash.string()))
            }
            if opts.mgf_hash == 0 {
                return decrypt_oaep_inner(opts.hash.new(), opts.hash.new(), priv, ciphertext, opts.label)
            } else {
                return decrypt_oaep_inner(opts.hash.new(), opts.mgf_hash.new(), priv, ciphertext, opts.label)
            }
        }
        &PKCS1v15DecryptOptions as opts => {
            {
                let l = opts.session_key_len
                if l > 0 {
                    plaintext = ([byte])::with_length(l)
                    {
                        let (_, err) = io::read_full(rand, plaintext)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    {
                        let err = decrypt_pkcs1v15_session_key(rand, priv, ciphertext, plaintext)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    return (plaintext, nil)
                } else {
                    return decrypt_pkcs1v15(rand, priv, ciphertext)
                }
            }
        }
        _ => {
            return (nil, errors::new("crypto/rsa: invalid options for Decrypt"))
        }
    }
}

export struct PrecomputedValues {
    export dp: &big::Int,
    export dq: &big::Int,
    export qinv: &big::Int,
    export crt_values: [CRTValue],
    fips: &rsa::PrivateKey,
}

// CRTValue contains the precomputed Chinese remainder theorem values.
export struct CRTValue {
    export exp: &big::Int,
    export coeff: &big::Int,
    export r: &big::Int,
}

// PrivateKey.validate performs basic sanity checks on the key.
// It returns nil if the key is valid, or else an error describing a problem.
// It runs faster on valid keys if run after `PrivateKey.precompute`.
export function (mutable priv: &PrivateKey).validate() -> Error {
    if priv.primes.length() < 2 {
        return errors::new("crypto/rsa: missing primes")
    }
    if priv.precomputed_is_consistent() {
        return nil
    }
    if priv.precomputed.fips != nil {
        return errors::new("crypto/rsa: precomputed values are inconsistent with the key")
    }
    let (_, err) = priv.precompute_inner()
    return err
}

function (mutable priv: &PrivateKey).precomputed_is_consistent() -> boolean {
    if priv.precomputed.fips == nil {
        return false
    }
    let (n, e, d, p, q, d_p, d_q, q_inv) = priv.precomputed.fips.export()
    if not big_int_equal_to_bytes(priv.public_key.n, n) or priv.public_key.e != e or not big_int_equal_to_bytes(priv.d, d) {
        return false
    }
    if priv.primes.length() != 2 {
        return p == nil and q == nil and d_p == nil and d_q == nil and q_inv == nil
    }
    return big_int_equal_to_bytes(priv.primes[0], p) and big_int_equal_to_bytes(priv.primes[1], q) and big_int_equal_to_bytes(priv.precomputed.dp, d_p) and big_int_equal_to_bytes(priv.precomputed.dq, d_q) and big_int_equal_to_bytes(priv.precomputed.qinv, q_inv)
}

// bigIntEqual reports whether a and b are equal, ignoring leading zero bytes in
// b, and leaking only their bit length through timing side-channels.
function big_int_equal_to_bytes(mutable a: &big::Int, b: [byte]) -> boolean {
    if a == nil or a.bit_len() > b.length() * 8 {
        return false
    }
    let buf = a.fill_bytes(([byte])::with_length(b.length()))
    return subtle::constant_time_compare(buf, b) == 1
}

// rsa1024min is a GODEBUG that re-enables weak RSA keys if set to "0".
// See https://go.dev/issue/68762.
let mutable rsa1024min = godebug::new("rsa1024min")

function check_key_size(size: integer) -> Error {
    if size >= 1024 {
        return nil
    }
    if rsa1024min.value() == "0" {
        rsa1024min.inc_non_default()
        return nil
    }
    return fmt::errorf("crypto/rsa: %d-bit keys are insecure (see https://go.dev/pkg/crypto/rsa#hdr-Minimum_key_size)", size)
}

function check_public_key_size(mutable k: &PublicKey) -> Error {
    if k.n == nil {
        return errors::new("crypto/rsa: missing public modulus")
    }
    return check_key_size(k.n.bit_len())
}

// generate_key generates a random RSA private key of the given bit size.
// If bits is less than 1024, `generate_key` returns an error. See the "[Minimum
// key size]" section for further details.
// Since Go 1.26, a secure source of random bytes is always used, and the Reader is
// ignored unless GODEBUG=cryptocustomrand=1 is set. This setting will be removed
// in a future Go release. Instead, use [testing/cryptotest.SetGlobalRandom].
// [Minimum key size]: https://pkg.go.dev/crypto/rsa#hdr-Minimum_key_size
export function generate_key(mutable random: io::Reader, bits: integer) -> (&PrivateKey, Error) {
    {
        let err = check_key_size(bits)
        if err != nil {
            return (nil, err)
        }
    }
    if boring::ENABLED and rand::is_default_reader(random) and (bits == 2048 or bits == 3072 or bits == 4096) {
        let (b_n, b_e, b_d, b_p, b_q, b_dp, b_dq, b_qinv, err) = boring::generate_key_rsa(bits)
        if err != nil {
            return (nil, err)
        }
        let n = bbig::dec(b_n)
        let mutable e_1 = bbig::dec(b_e)
        let d_1 = bbig::dec(b_d)
        let p_1 = bbig::dec(b_p)
        let q_1 = bbig::dec(b_q)
        let dp = bbig::dec(b_dp)
        let dq = bbig::dec(b_dq)
        let qinv = bbig::dec(b_qinv)
        let e64 = e_1.int64()
        if not e_1.is_int64() or e64 as integer as int64 != e64 {
            return (nil, errors::new("crypto/rsa: generated key exponent too large"))
        }
        let key = &PrivateKey {
            public_key: PublicKey { n: n, e: e64 as integer },
            d: d_1,
            primes: [p_1, q_1],
            precomputed: PrecomputedValues { dp: dp, dq: dq, qinv: qinv, crt_values: ([CRTValue])::with_length(0) },
        }
        return (key, nil)
    }
    random = rand::custom_reader(random)
    if fips140only::enforced() and bits < 2048 {
        return (nil, errors::new("crypto/rsa: use of keys smaller than 2048 bits is not allowed in FIPS 140-only mode"))
    }
    if fips140only::enforced() and bits % 2 == 1 {
        return (nil, errors::new("crypto/rsa: use of keys with odd size is not allowed in FIPS 140-only mode"))
    }
    if fips140only::enforced() and not fips140only::approved_random_reader(random) {
        return (nil, errors::new("crypto/rsa: only crypto/rand.Reader is allowed in FIPS 140-only mode"))
    }
    let (mutable k, mutable err) = rsa::generate_key(random, bits)
    if bits < 256 and err != nil {
        {
            let mutable i = 1
            while i < 8 and err != nil {
                (k, err) = rsa::generate_key(random, bits)
                i += 1
            }
        }
    }
    if err != nil {
        return (nil, err)
    }
    let (n, e, d, p, q, d_p, d_q, q_inv) = k.export()
    let key = &PrivateKey {
        public_key: PublicKey { n: (&big::Int {}).set_bytes(n), e: e },
        d: (&big::Int {}).set_bytes(d),
        primes: [(&big::Int {}).set_bytes(p), (&big::Int {}).set_bytes(q)],
        precomputed: PrecomputedValues {
            fips: k,
            dp: (&big::Int {}).set_bytes(d_p),
            dq: (&big::Int {}).set_bytes(d_q),
            qinv: (&big::Int {}).set_bytes(q_inv),
            crt_values: ([CRTValue])::with_length(0),
        },
    }
    return (key, nil)
}

// generate_multi_prime_key generates a multi-prime RSA keypair of the given bit
// size and the given random source.
// Table 1 in "[On the Security of Multi-prime RSA]" suggests maximum numbers of
// primes for a given bit size.
// Although the public keys are compatible (actually, indistinguishable) from
// the 2-prime case, the private keys are not. Thus it may not be possible to
//export multi-prime private keys in certain formats or to subsequently import
// them into other code.
// This package does not implement CRT optimizations for multi-prime RSA, so the
// keys with more than two primes will have worse performance.
// Since Go 1.26, a secure source of random bytes is always used, and the Reader is
// ignored unless GODEBUG=cryptocustomrand=1 is set. This setting will be removed
// in a future Go release. Instead, use [testing/cryptotest.SetGlobalRandom].
// Deprecated: The use of this function with a number of primes different from
// two is not recommended for the above security, compatibility, and performance
// reasons. Use `generate_key` instead.
// [On the Security of Multi-prime RSA]: http://www.cacr.math.uwaterloo.ca/techreports/2006/cacr2006-16.pdf
export function generate_multi_prime_key(mutable random: io::Reader, nprimes: integer, bits: integer) -> (&PrivateKey, Error) {
    if nprimes == 2 {
        return generate_key(random, bits)
    }
    if fips140only::enforced() {
        return (nil, errors::new("crypto/rsa: multi-prime RSA is not allowed in FIPS 140-only mode"))
    }
    random = rand::custom_reader(random)
    let mutable priv = &PrivateKey {}
    priv.public_key.e = 65537
    if nprimes < 2 {
        return (nil, errors::new("crypto/rsa: GenerateMultiPrimeKey: nprimes must be >= 2"))
    }
    if bits < 64 {
        let prime_limit = ((1 as uint64) << ((bits / nprimes) as uint)) as float
        let mutable pi = prime_limit / (math::log(prime_limit) - 1)
        pi /= 4
        pi /= 2
        if pi <= nprimes as float {
            return (nil, errors::new("crypto/rsa: too few primes of given length to generate an RSA key"))
        }
    }
    let mutable primes = ([&big::Int])::with_length(nprimes)
    label 'next_set_of_primes:
    loop {
        let mutable todo = bits
        if nprimes >= 7 {
            todo += (nprimes - 2) / 5
        }
        {
            let mutable i = 0
            while i < nprimes {
                let mutable err: Error = nil
                (primes[i], err) = cryptorand::prime(random, todo / (nprimes - i))
                if err != nil {
                    return (nil, err)
                }
                todo -= primes[i].bit_len()
                i += 1
            }
        }
        for (i, prime) in primes {
            {
                let mutable j = 0
                while j < i {
                    if prime.cmp(primes[j]) == 0 {
                        continue 'next_set_of_primes
                    }
                    j += 1
                }
            }
        }
        let mutable n = (&big::Int {}).set(big_one)
        let mutable totient = (&big::Int {}).set(big_one)
        let mutable pminus1 = &big::Int {}
        for prime in primes {
            n.mul(n, prime)
            pminus1.sub(prime, big_one)
            totient.mul(totient, pminus1)
        }
        if n.bit_len() != bits {
            continue 'next_set_of_primes
        }
        priv.d = &big::Int {}
        let e = big::new_int(priv.public_key.e as int64)
        let ok = priv.d.mod_inverse(e, totient)
        if ok != nil {
            priv.primes = primes
            priv.public_key.n = n
            break
        }
    }
    priv.precompute()
    {
        let err = priv.validate()
        if err != nil {
            return (nil, err)
        }
    }
    return (priv, nil)
}

// err_message_too_long is returned when attempting to encrypt or sign a message
// which is too large for the size of the key. When using `sign_pss`, this can also
// be returned if the size of the salt is too large.
export let err_message_too_long = errors::new("crypto/rsa: message too long for RSA key size")

// err_decryption represents a failure to decrypt a message.
// It is deliberately vague to avoid adaptive attacks.
export let err_decryption = errors::new("crypto/rsa: decryption error")

// err_verification represents a failure to verify a signature.
// It is deliberately vague to avoid adaptive attacks.
export let err_verification = errors::new("crypto/rsa: verification error")

// PrivateKey.precompute performs some calculations that speed up private key operations in
// the future. It is safe to run on non-validated private keys, and it can speed
// up future calls to `PrivateKey.validate` for valid keys.
// Precompute writes to the Precomputed field, so it must not be called
// concurrently with any other method.
// Precompute does not return an error. Applications should call
// `PrivateKey.validate` after Precompute to check for any problems with the
// key, including any that would cause Precompute to fail.
// Calling Precompute on a key that has already been precomputed is a no-op.
export function (mutable priv: &PrivateKey).precompute() {
    if priv.precomputed_is_consistent() {
        return
    }
    let (precomputed, err) = priv.precompute_inner()
    if err != nil {
        priv.precomputed.fips = nil
        return
    }
    priv.precomputed = precomputed
}

// PrivateKey.precompute_inner calculates the PrecomputedValues for priv and returns them.
// It does NOT modify priv and is safe for concurrent use.
function (mutable priv: &PrivateKey).precompute_inner() -> (PrecomputedValues, Error) {
    let mutable precomputed = PrecomputedValues {}
    if priv.public_key.n == nil {
        return (precomputed, errors::new("crypto/rsa: missing public modulus"))
    }
    if priv.d == nil {
        return (precomputed, errors::new("crypto/rsa: missing private exponent"))
    }
    if priv.primes.length() != 2 {
        return priv.precompute_legacy()
    }
    if priv.primes[0] == nil {
        return (precomputed, errors::new("crypto/rsa: prime P is nil"))
    }
    if priv.primes[1] == nil {
        return (precomputed, errors::new("crypto/rsa: prime Q is nil"))
    }
    if priv.precomputed.dp != nil and priv.precomputed.dq != nil and priv.precomputed.qinv != nil {
        let (k, err) = rsa::new_private_key_with_precomputation(priv.public_key.n.bytes(), priv.public_key.e, priv.d.bytes(), priv.primes[0].bytes(), priv.primes[1].bytes(), priv.precomputed.dp.bytes(), priv.precomputed.dq.bytes(), priv.precomputed.qinv.bytes())
        if err != nil {
            return (precomputed, err)
        }
        precomputed = priv.precomputed
        precomputed.fips = k
        precomputed.crt_values = ([CRTValue])::with_length(0)
        return (precomputed, nil)
    }
    let (mutable k, err) = rsa::new_private_key(priv.public_key.n.bytes(), priv.public_key.e, priv.d.bytes(), priv.primes[0].bytes(), priv.primes[1].bytes())
    if err != nil {
        return (precomputed, err)
    }
    precomputed.fips = k
    let (_, _, _, _, _, d_p, d_q, q_inv) = k.export()
    precomputed.dp = (&big::Int {}).set_bytes(d_p)
    precomputed.dq = (&big::Int {}).set_bytes(d_q)
    precomputed.qinv = (&big::Int {}).set_bytes(q_inv)
    precomputed.crt_values = ([CRTValue])::with_length(0)
    return (precomputed, nil)
}

function (mutable priv: &PrivateKey).precompute_legacy() -> (PrecomputedValues, Error) {
    let mutable precomputed = PrecomputedValues {}
    let (k, err) = rsa::new_private_key_without_crt(priv.public_key.n.bytes(), priv.public_key.e, priv.d.bytes())
    if err != nil {
        return (precomputed, err)
    }
    precomputed.fips = k
    if priv.primes.length() < 2 {
        return (precomputed, nil)
    }
    for prime in priv.primes {
        if prime == nil {
            return (precomputed, errors::new("crypto/rsa: prime factor is nil"))
        }
        if prime.cmp(big_one) <= 0 {
            return (precomputed, errors::new("crypto/rsa: prime factor is <= 1"))
        }
    }
    precomputed.dp = (&big::Int {}).sub(priv.primes[0], big_one)
    precomputed.dp.mod(priv.d, precomputed.dp)
    precomputed.dq = (&big::Int {}).sub(priv.primes[1], big_one)
    precomputed.dq.mod(priv.d, precomputed.dq)
    precomputed.qinv = (&big::Int {}).mod_inverse(priv.primes[1], priv.primes[0])
    if precomputed.qinv == nil {
        return (precomputed, errors::new("crypto/rsa: prime factors are not relatively prime"))
    }
    let mutable r = (&big::Int {}).mul(priv.primes[0], priv.primes[1])
    precomputed.crt_values = ([CRTValue])::with_length(priv.primes.length() - 2)
    {
        let mutable i = 2
        while i < priv.primes.length() {
            let prime = priv.primes[i]
            let mutable values = &precomputed.crt_values[i - 2]
            values.exp = (&big::Int {}).sub(prime, big_one)
            values.exp.mod(priv.d, values.exp)
            values.r = (&big::Int {}).set(r)
            values.coeff = (&big::Int {}).mod_inverse(r, prime)
            if values.coeff == nil {
                return (precomputed, errors::new("crypto/rsa: prime factors are not relatively prime"))
            }
            r.mul(r, prime)
            i += 1
        }
    }
    return (precomputed, nil)
}

function fips_public_key(mutable pub: &PublicKey) -> (&rsa::PublicKey, Error) {
    let (n, err) = bigmod::new_modulus(pub.n.bytes())
    if err != nil {
        return (nil, err)
    }
    return (&rsa::PublicKey { n: n, e: pub.e }, nil)
}

// fips_private_key returns the *rsa.PrivateKey corresponding to priv, using the
// precomputed values if available, and calculating them if not.
// It does NOT modify priv and is safe for concurrent use.
function fips_private_key(mutable priv: &PrivateKey) -> (&rsa::PrivateKey, Error) {
    if priv.precomputed.fips != nil {
        return (priv.precomputed.fips, nil)
    }
    let (precomputed, err) = priv.precompute_inner()
    if err != nil {
        return (nil, err)
    }
    return (precomputed.fips, nil)
}
