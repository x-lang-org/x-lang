// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package mldsa implements the post-quantum ML-DSA signature scheme specified
// in [FIPS 204].
//
// This package is unavailable if using the [FIPS 140-3 Go Cryptographic Module]
// v1.0.0, in which case [GenerateKey], [NewPrivateKey], [NewPublicKey], and
// [Verify] will return an error. It is available if using v1.26.0 or later.
//
// [FIPS 204]: https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.204.pdf
// [FIPS 140-3 Go Cryptographic Module]: https://go.dev/doc/security/fips140

// Translated from go1.27.5 src/crypto/mldsa/mldsa.go
module mldsa

import crypto

export const PRIVATE_KEY_SIZE = 32

export const MLDSA44_PUBLIC_KEY_SIZE = 1312

export const MLDSA65_PUBLIC_KEY_SIZE = 1952

export const MLDSA87_PUBLIC_KEY_SIZE = 2592

export const MLDSA44_SIGNATURE_SIZE = 2420

export const MLDSA65_SIGNATURE_SIZE = 3309

export const MLDSA87_SIGNATURE_SIZE = 4627

// Parameters represents one of the fixed parameter sets defined in FIPS 204.
// Most applications should use `mldsa44`.
// Multiple invocations of `mldsa44`, `mldsa65`, or `mldsa87` will return the
// same respective value, which can be used for equality checks and switch
// statements. The returned value is safe for concurrent use.
export struct Parameters {
    name: string,
    public_key_size_field: integer,
    signature_size_field: integer,
}

// mldsa44 returns the ML-DSA-44 parameter set defined in FIPS 204.
export function mldsa44() -> Parameters {
    return Parameters { name: "ML-DSA-44", public_key_size_field: MLDSA44_PUBLIC_KEY_SIZE, signature_size_field: MLDSA44_SIGNATURE_SIZE }
}

// mldsa65 returns the ML-DSA-65 parameter set defined in FIPS 204.
export function mldsa65() -> Parameters {
    return Parameters { name: "ML-DSA-65", public_key_size_field: MLDSA65_PUBLIC_KEY_SIZE, signature_size_field: MLDSA65_SIGNATURE_SIZE }
}

// mldsa87 returns the ML-DSA-87 parameter set defined in FIPS 204.
export function mldsa87() -> Parameters {
    return Parameters { name: "ML-DSA-87", public_key_size_field: MLDSA87_PUBLIC_KEY_SIZE, signature_size_field: MLDSA87_SIGNATURE_SIZE }
}

// Parameters.public_key_size returns the size of public keys for this parameter set, in bytes.
export function (params: Parameters).public_key_size() -> integer {
    return params.public_key_size_field
}

// Parameters.signature_size returns the size of signatures for this parameter set, in bytes.
export function (params: Parameters).signature_size() -> integer {
    return params.signature_size_field
}

// Parameters.string returns the name of the parameter set, e.g. "ML-DSA-44".
export function (params: Parameters).string() -> string {
    return params.name
}

// Options contains additional options for signing and verifying ML-DSA signatures.
export struct Options {
    export context: string,
}

// Options.hash_func returns zero, to implement the `crypto::SignerOpts` interface.
export function (opts: &Options).hash_func() -> crypto::Hash {
    return 0
}
