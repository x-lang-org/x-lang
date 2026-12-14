// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package sha512 implements the SHA-384, SHA-512, SHA-512/224, and SHA-512/256
// hash algorithms as defined in FIPS 180-4.
//
// All the hash.Hash implementations returned by this package also
// implement encoding.BinaryMarshaler and encoding.BinaryUnmarshaler to
// marshal and unmarshal the internal state of the hash.

// Translated from go1.27.5 src/crypto/sha512/sha512.go
module sha512

import crypto
import crypto.internal.boring
import crypto.internal.fips140.sha512
import hash

function init() {
    crypto::register_hash(crypto::SHA384, new384)
    crypto::register_hash(crypto::SHA512, new)
    crypto::register_hash(crypto::SHA512_224, new512_224)
    crypto::register_hash(crypto::SHA512_256, new512_256)
}

// SIZE is the size, in bytes, of a SHA-512 checksum.
export const SIZE = 64

// SIZE224 is the size, in bytes, of a SHA-512/224 checksum.
export const SIZE224 = 28

// SIZE256 is the size, in bytes, of a SHA-512/256 checksum.
export const SIZE256 = 32

// SIZE384 is the size, in bytes, of a SHA-384 checksum.
export const SIZE384 = 48

// BLOCK_SIZE is the block size, in bytes, of the SHA-512/224,
// SHA-512/256, SHA-384 and SHA-512 hash functions.
export const BLOCK_SIZE = 128

// new returns a new `hash::Hash` computing the SHA-512 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new() -> hash::Hash {
    if boring::ENABLED {
        return boring::new_sha512()
    }
    return sha512::new()
}

// new512_224 returns a new `hash::Hash` computing the SHA-512/224 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new512_224() -> hash::Hash {
    return sha512::new512_224()
}

// new512_256 returns a new `hash::Hash` computing the SHA-512/256 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new512_256() -> hash::Hash {
    return sha512::new512_256()
}

// new384 returns a new `hash::Hash` computing the SHA-384 checksum. The Hash
// also implements [encoding.BinaryMarshaler], [encoding.BinaryAppender] and
// [encoding.BinaryUnmarshaler] to marshal and unmarshal the internal
// state of the hash.
export function new384() -> hash::Hash {
    if boring::ENABLED {
        return boring::new_sha384()
    }
    return sha512::new384()
}

// sum512 returns the SHA512 checksum of the data.
export function sum512(data: [byte]) -> [byte; SIZE] {
    if boring::ENABLED {
        return boring::sha512(data)
    }
    let h = new()
    h.write(data)
    let sum: [byte; SIZE] = ([byte; 64])::zero()
    h.sum(sum[..<0])
    return sum
}

// sum384 returns the SHA384 checksum of the data.
export function sum384(data: [byte]) -> [byte; SIZE384] {
    if boring::ENABLED {
        return boring::sha384(data)
    }
    let h = new384()
    h.write(data)
    let sum: [byte; SIZE384] = ([byte; 48])::zero()
    h.sum(sum[..<0])
    return sum
}

// sum512_224 returns the Sum512/224 checksum of the data.
export function sum512_224(data: [byte]) -> [byte; SIZE224] {
    let h = new512_224()
    h.write(data)
    let sum: [byte; SIZE224] = ([byte; 28])::zero()
    h.sum(sum[..<0])
    return sum
}

// sum512_256 returns the Sum512/256 checksum of the data.
export function sum512_256(data: [byte]) -> [byte; SIZE256] {
    let h = new512_256()
    h.write(data)
    let sum: [byte; SIZE256] = ([byte; 32])::zero()
    h.sum(sum[..<0])
    return sum
}
