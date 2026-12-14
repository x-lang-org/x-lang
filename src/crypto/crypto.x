// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package crypto collects common cryptographic constants.

// Translated from go1.27.5 src/crypto/crypto.go
module crypto

import hash
import io
import strconv

// Hash identifies a cryptographic hash function that is implemented in another
// package.
export type Hash = uint

// Hash.hash_func simply returns the value of h so that `Hash` implements `SignerOpts`.
export function (h: Hash).hash_func() -> Hash {
    return h
}

export function (h: Hash).string() -> string {
    when h is {
        MD4 => {
            return "MD4"
        }
        MD5 => {
            return "MD5"
        }
        SHA1 => {
            return "SHA-1"
        }
        SHA224 => {
            return "SHA-224"
        }
        SHA256 => {
            return "SHA-256"
        }
        SHA384 => {
            return "SHA-384"
        }
        SHA512 => {
            return "SHA-512"
        }
        MD5_SHA1 => {
            return "MD5+SHA1"
        }
        RIPEMD160 => {
            return "RIPEMD-160"
        }
        SHA3_224 => {
            return "SHA3-224"
        }
        SHA3_256 => {
            return "SHA3-256"
        }
        SHA3_384 => {
            return "SHA3-384"
        }
        SHA3_512 => {
            return "SHA3-512"
        }
        SHA512_224 => {
            return "SHA-512/224"
        }
        SHA512_256 => {
            return "SHA-512/256"
        }
        BLAKE2S_256 => {
            return "BLAKE2s-256"
        }
        BLAKE2B_256 => {
            return "BLAKE2b-256"
        }
        BLAKE2B_384 => {
            return "BLAKE2b-384"
        }
        BLAKE2B_512 => {
            return "BLAKE2b-512"
        }
        MLDSA_MU => {
            return "ML-DSA μ message representative"
        }
        _ => {
            return "unknown hash value " + strconv::itoa(h as integer)
        }
    }
}

export const MD4: Hash = 1

export const MD5: Hash = 2

export const SHA1: Hash = 3

export const SHA224: Hash = 4

export const SHA256: Hash = 5

export const SHA384: Hash = 6

export const SHA512: Hash = 7

export const MD5_SHA1: Hash = 8

export const RIPEMD160: Hash = 9

export const SHA3_224: Hash = 10

export const SHA3_256: Hash = 11

export const SHA3_384: Hash = 12

export const SHA3_512: Hash = 13

export const SHA512_224: Hash = 14

export const SHA512_256: Hash = 15

export const BLAKE2S_256: Hash = 16

export const BLAKE2B_256: Hash = 17

export const BLAKE2B_384: Hash = 18

export const BLAKE2B_512: Hash = 19

// MLDSA_MU is a sentinel value for a [pre-hashed μ message representative].
// It has no implementation, but is used as a `SignerOpts.hash_func` return
// value for [crypto/mldsa.PrivateKey.Sign].
// [pre-hashed μ message representative]: https://www.rfc-editor.org/rfc/rfc9881.html#externalmu
export const MLDSA_MU: Hash = 20

const MAX_HASH: Hash = 21

let digest_sizes: [uint8] = [0, 16, 16, 20, 28, 32, 48, 64, 36, 20, 28, 32, 48, 64, 28, 32, 32, 32, 48, 64, 64]

// Hash.size returns the length, in bytes, of a digest resulting from the given hash
// function. It doesn't require that the hash function in question be linked
// into the program.
export function (h: Hash).size() -> integer {
    if h > 0 and h < MAX_HASH {
        return digest_sizes[h] as integer
    }
    panic("crypto: Size of unknown hash function")
}

let mutable hashes = ([() -> hash::Hash])::with_length(MAX_HASH)

// Hash.new returns a new hash.Hash calculating the given hash function. New panics
// if the hash function is not linked into the binary.
export function (h: Hash).new() -> hash::Hash {
    if h > 0 and h < MAX_HASH {
        let f = hashes[h]
        if f != nil {
            return f()
        }
    }
    panic("crypto: requested hash function unavailable: " + h.string())
}

// Hash.available reports whether the given hash function is linked into the binary.
export function (h: Hash).available() -> boolean {
    return h < MAX_HASH and hashes[h] != nil
}

// register_hash registers a function that returns a new instance of the given
// hash function. This is intended to be called from the init function in
// packages that implement hash functions.
export function register_hash(h: Hash, f: () -> hash::Hash) {
    if h == 0 or h >= MAX_HASH {
        panic("crypto: RegisterHash of unknown hash function")
    }
    if h == MLDSA_MU {
        panic("crypto: cannot RegisterHash for MLDSAMu")
    }
    hashes[h] = f
}

// PublicKey represents a public key using an unspecified algorithm.
// Although this type is an empty interface for backwards compatibility reasons,
// all public key types in the standard library implement the following interface
// interface{
// Equal(x crypto.PublicKey) bool
// }
// which can be used for increased type safety within applications.
export type PublicKey = any

// PrivateKey represents a private key using an unspecified algorithm.
// Although this type is an empty interface for backwards compatibility reasons,
// all private key types in the standard library implement the following interface
// interface{
// Public() crypto.PublicKey
// Equal(x crypto.PrivateKey) bool
// }
// as well as purpose-specific interfaces such as `Signer` and `Decrypter`, which
// can be used for increased type safety within applications.
export type PrivateKey = any

// Signer is an interface for an opaque private key that can be used for
// signing operations. For example, an RSA key kept in a hardware module.
export interface Signer {
    function public() -> PublicKey
    function sign(rand: io::Reader, digest: [byte], opts: SignerOpts) -> ([byte], Error)
}

// MessageSigner is an interface for an opaque private key that can be used for
// signing operations where the message is not pre-hashed by the caller.
// It is a superset of the Signer interface so that it can be passed to APIs
// which accept Signer, which may try to do an interface upgrade.
// MessageSigner.SignMessage and MessageSigner.Sign should produce the same
// result given the same opts. In particular, MessageSigner.SignMessage should
// only accept a zero opts.HashFunc if the Signer would also accept messages
// which are not pre-hashed.
// Implementations which do not provide the pre-hashed Sign API should implement
// Signer.Sign by always returning an error.
export interface MessageSigner extends Signer {
    function sign_message(rand: io::Reader, msg: [byte], opts: SignerOpts) -> ([byte], Error)
}

// SignerOpts contains options for signing with a `Signer`.
export interface SignerOpts {
    function hash_func() -> Hash
}

// Decrypter is an interface for an opaque private key that can be used for
// asymmetric decryption operations. An example would be an RSA key
// kept in a hardware module.
export interface Decrypter {
    function public() -> PublicKey
    function decrypt(rand: io::Reader, msg: [byte], opts: DecrypterOpts) -> ([byte], Error)
}

export type DecrypterOpts = any

// sign_message signs msg with signer. If signer implements `MessageSigner`,
// `MessageSigner.sign_message` is called directly. Otherwise, msg is hashed
// with opts.HashFunc() and signed with `Signer.sign`.
export function sign_message(signer: Signer, rand: io::Reader, mutable msg: [byte], opts: SignerOpts) -> ([byte], Error) {
    {
        let (ms, ok) = try_as<MessageSigner>(signer)
        if ok {
            return ms.sign_message(rand, msg, opts)
        }
    }
    {
        let hash = opts.hash_func()
        if hash != 0 {
            if not hash.available() {
                return (nil, hash as HashUnavailableError)
            }
            let h = hash.new()
            h.write(msg)
            msg = h.sum(nil)
        }
    }
    return signer.sign(rand, msg, opts)
}

type HashUnavailableError = Hash

export function (h: HashUnavailableError).error() -> string {
    return "crypto: requested hash function unavailable: " + (h as Hash).string()
}

// Decapsulator is an interface for an opaque private KEM key that can be used for
// decapsulation operations. For example, an ML-KEM key kept in a hardware module.
// It is implemented, for example, by [crypto/mlkem.DecapsulationKey768].
export interface Decapsulator {
    function encapsulator() -> Encapsulator
    function decapsulate(ciphertext: [byte]) -> ([byte], Error)
}

// Encapsulator is an interface for a public KEM key that can be used for
// encapsulation operations.
// It is implemented, for example, by [crypto/mlkem.EncapsulationKey768].
export interface Encapsulator {
    function bytes() -> [byte]
    function encapsulate() -> ([byte], [byte])
}
