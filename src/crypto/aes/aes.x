// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package aes implements AES encryption (formerly Rijndael), as defined in
// U.S. Federal Information Processing Standards Publication 197.
//
// The AES operations in this package are not implemented using constant-time algorithms.
// An exception is when running on systems with enabled hardware support for AES
// that makes these operations constant-time. Examples include amd64 systems using AES-NI
// extensions and s390x systems using Message-Security-Assist extensions.
// On such systems, when the result of NewCipher is passed to cipher.NewGCM,
// the GHASH operation used by GCM is also constant-time.

// Translated from go1.27.5 src/crypto/aes/aes.go
module aes

import crypto.cipher
import crypto.internal.boring
import crypto.internal.fips140.aes
import strconv

// The AES block size in bytes.
export const BLOCK_SIZE = 16

export type KeySizeError = integer

export function (k: KeySizeError).error() -> string {
    return "crypto/aes: invalid key size " + strconv::itoa(k as integer)
}

// new_cipher creates and returns a new `cipher::Block`.
// The key argument must be the AES key,
// either 16, 24, or 32 bytes to select
// AES-128, AES-192, or AES-256.
export function new_cipher(key: [byte]) -> (cipher::Block, Error) {
    let k = key.length()
    when k is {
        16 | 24 | 32 => {
            break
        }
        _ => {
            return (nil, k as KeySizeError)
        }
    }
    if boring::ENABLED {
        return boring::new_aes_cipher(key)
    }
    return aes::new(key)
}
