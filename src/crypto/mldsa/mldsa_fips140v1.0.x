// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build fips140v1.0

// Translated from go1.27.5 src/crypto/mldsa/mldsa_fips140v1.0.go
module mldsa

import crypto
import errors
import io

let err_unavailable = errors::new("mldsa: unavailable in FIPS 140-3 Go Cryptographic Module v1.0.0")

// PrivateKey is an in-memory ML-DSA private key. It implements `crypto::Signer`
// and the informal extended `crypto::PrivateKey` interface.
// A PrivateKey is safe for concurrent use.
export struct PrivateKey {}

// generate_key generates a new random ML-DSA private key.
export function generate_key(params: Parameters) -> (&PrivateKey, Error) {
    return (nil, err_unavailable)
}

// new_private_key decodes an ML-DSA private key from the given seed.
// The seed must be exactly [PrivateKeySize] bytes long.
export function new_private_key(params: Parameters, seed: [byte]) -> (&PrivateKey, Error) {
    return (nil, err_unavailable)
}

// PrivateKey.public returns the corresponding `PublicKey` for this private key.
// It implements the `crypto::Signer` interface.
export function (sk: &PrivateKey).public() -> crypto::PublicKey {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PrivateKey.equal reports whether sk and x are the same key (i.e. they are derived from
// the same seed).
// If x is not a *PrivateKey, Equal returns false.
export function (sk: &PrivateKey).equal(x: crypto::PrivateKey) -> boolean {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PrivateKey.public_key returns the corresponding `PublicKey` for this private key.
export function (sk: &PrivateKey).public_key() -> &PublicKey {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PrivateKey.bytes returns the private key seed.
export function (sk: &PrivateKey).bytes() -> [byte] {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PrivateKey.sign returns a signature of the given message using this private key.
// If opts is nil or opts.HashFunc returns zero, the message is signed directly.
// If opts.HashFunc returns `crypto::MLDSA_MU`, the provided message must be a
// [pre-hashed μ message representative]. opts can be of type *[Options].
// The io.Reader argument is ignored.
// [pre-hashed μ message representative]: https://www.rfc-editor.org/rfc/rfc9881.html#externalmu
export function (sk: &PrivateKey).sign(_: io::Reader, message: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PrivateKey.sign_deterministic works like `PrivateKey.sign`, but the signature is
// deterministic.
export function (sk: &PrivateKey).sign_deterministic(message: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PublicKey is an ML-DSA public key. It implements the informal extended
// `crypto::PublicKey` interface.
// A PublicKey is safe for concurrent use.
export struct PublicKey {}

// new_public_key creates a new ML-DSA public key from the given encoding.
export function new_public_key(params: Parameters, encoding: [byte]) -> (&PublicKey, Error) {
    return (nil, err_unavailable)
}

// PublicKey.bytes returns the public key encoding.
export function (pk: &PublicKey).bytes() -> [byte] {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PublicKey.equal reports whether pk and x are the same key (i.e. they have the same
// encoding).
// If x is not a *PublicKey, Equal returns false.
export function (pk: &PublicKey).equal(x: crypto::PublicKey) -> boolean {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// PublicKey.parameters returns the parameters associated with this public key.
export function (pk: &PublicKey).parameters() -> Parameters {
    panic("mldsa: methods are unreachable in FIPS 140-3 Go Cryptographic Module v1.0.0")
}

// verify reports whether signature is a valid signature of message by pk.
// If opts is nil, it's equivalent to the zero value of Options.
export function verify(pk: &PublicKey, message: [byte], signature: [byte], opts: &Options) -> Error {
    return err_unavailable
}
