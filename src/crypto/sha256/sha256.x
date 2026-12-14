// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha256 implements the SHA224 and SHA256 hash algorithms as defined
// in FIPS 180-4.

// Translated from go1.27.5 src/crypto/sha256/sha256.go
module sha256

import crypto
import crypto.internal.boring
import crypto.internal.fips140.sha256
import hash

function init() {
    crypto::register_hash(crypto::SHA224, new224)
    crypto::register_hash(crypto::SHA256, new)
}

// The size of a SHA256 checksum in bytes.
export const SIZE = 32

// The size of a SHA224 checksum in bytes.
export const SIZE224 = 28

// The blocksize of SHA256 and SHA224 in bytes.
export const BLOCK_SIZE = 64

// new returns a new `hash::Hash` computing the SHA256 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new() -> hash::Hash {
    if boring::ENABLED {
        return boring::new_sha256()
    }
    return sha256::new()
}

// new224 returns a new `hash::Hash` computing the SHA224 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new224() -> hash::Hash {
    if boring::ENABLED {
        return boring::new_sha224()
    }
    return sha256::new224()
}

// sum256 returns the SHA256 checksum of the data.
export function sum256(data: [byte]) -> [byte; SIZE] {
    if boring::ENABLED {
        return boring::sha256(data)
    }
    let h = new()
    h.write(data)
    let sum: [byte; SIZE] = ([byte; 32])::zero()
    h.sum(sum[..<0])
    return sum
}

// sum224 returns the SHA224 checksum of the data.
export function sum224(data: [byte]) -> [byte; SIZE224] {
    if boring::ENABLED {
        return boring::sha224(data)
    }
    let h = new224()
    h.write(data)
    let sum: [byte; SIZE224] = ([byte; 28])::zero()
    h.sum(sum[..<0])
    return sum
}
