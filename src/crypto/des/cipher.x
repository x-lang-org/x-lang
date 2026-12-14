// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/des/cipher.go
module des

import crypto.cipher
import crypto.internal.fips140.alias
import crypto.internal.fips140only
import errors
import internal.byteorder
import strconv

// The DES block size in bytes.
export const BLOCK_SIZE = 8

export type KeySizeError = integer

export function (k: KeySizeError).error() -> string {
    return "crypto/des: invalid key size " + strconv::itoa(k as integer)
}

// DesCipher is an instance of DES encryption.
struct DesCipher {
    subkeys: [uint64; 16],
}

// new_cipher creates and returns a new `cipher::Block`.
export function new_cipher(key: [byte]) -> (cipher::Block, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/des: use of DES is not allowed in FIPS 140-only mode"))
    }
    if key.length() != 8 {
        return (nil, key.length() as KeySizeError)
    }
    let mutable c = &DesCipher {}
    c.generate_subkeys(key)
    return (c, nil)
}

export function (c: &DesCipher).block_size() -> integer {
    return BLOCK_SIZE
}

export function (c: &DesCipher).encrypt(dst: [byte], src: [byte]) {
    if src.length() < BLOCK_SIZE {
        panic("crypto/des: input not full block")
    }
    if dst.length() < BLOCK_SIZE {
        panic("crypto/des: output not full block")
    }
    if alias::inexact_overlap(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE]) {
        panic("crypto/des: invalid buffer overlap")
    }
    crypt_block(c.subkeys[..], dst, src, false)
}

export function (c: &DesCipher).decrypt(dst: [byte], src: [byte]) {
    if src.length() < BLOCK_SIZE {
        panic("crypto/des: input not full block")
    }
    if dst.length() < BLOCK_SIZE {
        panic("crypto/des: output not full block")
    }
    if alias::inexact_overlap(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE]) {
        panic("crypto/des: invalid buffer overlap")
    }
    crypt_block(c.subkeys[..], dst, src, true)
}

// A tripleDESCipher is an instance of TripleDES encryption.
struct TripleDESCipher {
    cipher1: DesCipher,
    cipher2: DesCipher,
    cipher3: DesCipher,
}

// new_triple_des_cipher creates and returns a new `cipher::Block`.
export function new_triple_des_cipher(key: [byte]) -> (cipher::Block, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/des: use of TripleDES is not allowed in FIPS 140-only mode"))
    }
    if key.length() != 24 {
        return (nil, key.length() as KeySizeError)
    }
    let mutable c = &TripleDESCipher {}
    c.cipher1.generate_subkeys(key[..<8])
    c.cipher2.generate_subkeys(key[8..<16])
    c.cipher3.generate_subkeys(key[16..])
    return (c, nil)
}

export function (c: &TripleDESCipher).block_size() -> integer {
    return BLOCK_SIZE
}

export function (c: &TripleDESCipher).encrypt(dst: [byte], src: [byte]) {
    if src.length() < BLOCK_SIZE {
        panic("crypto/des: input not full block")
    }
    if dst.length() < BLOCK_SIZE {
        panic("crypto/des: output not full block")
    }
    if alias::inexact_overlap(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE]) {
        panic("crypto/des: invalid buffer overlap")
    }
    let mutable b = byteorder::be_uint64(src)
    b = permute_initial_block(b)
    let mutable left = (b >> 32) as uint32
    let mutable right = b as uint32
    left = (left << 1) | (left >> 31)
    right = (right << 1) | (right >> 31)
    {
        let mutable i = 0
        while i < 8 {
            (left, right) = feistel(left, right, c.cipher1.subkeys[2 * i], c.cipher1.subkeys[2 * i + 1])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            (right, left) = feistel(right, left, c.cipher2.subkeys[15 - 2 * i], c.cipher2.subkeys[15 - (2 * i + 1)])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            (left, right) = feistel(left, right, c.cipher3.subkeys[2 * i], c.cipher3.subkeys[2 * i + 1])
            i += 1
        }
    }
    left = (left << 31) | (left >> 1)
    right = (right << 31) | (right >> 1)
    let pre_output = ((right as uint64) << 32) | (left as uint64)
    byteorder::be_put_uint64(dst, permute_final_block(pre_output))
}

export function (c: &TripleDESCipher).decrypt(dst: [byte], src: [byte]) {
    if src.length() < BLOCK_SIZE {
        panic("crypto/des: input not full block")
    }
    if dst.length() < BLOCK_SIZE {
        panic("crypto/des: output not full block")
    }
    if alias::inexact_overlap(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE]) {
        panic("crypto/des: invalid buffer overlap")
    }
    let mutable b = byteorder::be_uint64(src)
    b = permute_initial_block(b)
    let mutable left = (b >> 32) as uint32
    let mutable right = b as uint32
    left = (left << 1) | (left >> 31)
    right = (right << 1) | (right >> 31)
    {
        let mutable i = 0
        while i < 8 {
            (left, right) = feistel(left, right, c.cipher3.subkeys[15 - 2 * i], c.cipher3.subkeys[15 - (2 * i + 1)])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            (right, left) = feistel(right, left, c.cipher2.subkeys[2 * i], c.cipher2.subkeys[2 * i + 1])
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < 8 {
            (left, right) = feistel(left, right, c.cipher1.subkeys[15 - 2 * i], c.cipher1.subkeys[15 - (2 * i + 1)])
            i += 1
        }
    }
    left = (left << 31) | (left >> 1)
    right = (right << 31) | (right >> 1)
    let pre_output = ((right as uint64) << 32) | (left as uint64)
    byteorder::be_put_uint64(dst, permute_final_block(pre_output))
}
