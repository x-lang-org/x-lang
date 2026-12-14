// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/cbc.go
module aes

import crypto.internal.fips140
import crypto.internal.fips140.alias
import crypto.internal.fips140.subtle
import unsafe as _

export struct CBCEncrypter {
    b: Block,
    iv: [byte; BLOCK_SIZE],
}

//go:linkname new_cbc_encrypter crypto/internal/fips140/aes.NewCBCEncrypter
// new_cbc_encrypter returns a [cipher.BlockMode] which encrypts in cipher block
// chaining mode, using the given Block.
export function new_cbc_encrypter(b: &Block, iv: [byte; BLOCK_SIZE]) -> &CBCEncrypter {
    return &CBCEncrypter { b: *b, iv: iv }
}

export function (c: &CBCEncrypter).block_size() -> integer {
    return BLOCK_SIZE
}

export function (mutable c: &CBCEncrypter).crypt_blocks(dst: [byte], src: [byte]) {
    if src.length() % BLOCK_SIZE != 0 {
        panic("crypto/cipher: input not full blocks")
    }
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    fips140::record_approved()
    if src.length() == 0 {
        return
    }
    crypt_blocks_enc(&c.b, &c.iv, dst, src)
}

export function (x: &CBCEncrypter).set_iv(iv: [byte]) {
    if iv.length() != x.iv.length() {
        panic("cipher: incorrect length IV")
    }
    x.iv[..].copy_from(iv)
}

//go:linkname crypt_blocks_enc_generic crypto/internal/fips140/aes.cryptBlocksEncGeneric
function crypt_blocks_enc_generic(b: &Block, civ: &[byte; BLOCK_SIZE], mutable dst: [byte], mutable src: [byte]) {
    let mutable iv = civ[..]
    while src.length() > 0 {
        subtle::xor_bytes(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE], iv)
        encrypt_block(b, dst[..<BLOCK_SIZE], dst[..<BLOCK_SIZE])
        iv = dst[..<BLOCK_SIZE]
        src = src[BLOCK_SIZE..]
        dst = dst[BLOCK_SIZE..]
    }
    civ[..].copy_from(iv)
}

export struct CBCDecrypter {
    b: Block,
    iv: [byte; BLOCK_SIZE],
}

//go:linkname new_cbc_decrypter crypto/internal/fips140/aes.NewCBCDecrypter
// new_cbc_decrypter returns a [cipher.BlockMode] which decrypts in cipher block
// chaining mode, using the given Block.
export function new_cbc_decrypter(b: &Block, iv: [byte; BLOCK_SIZE]) -> &CBCDecrypter {
    return &CBCDecrypter { b: *b, iv: iv }
}

export function (c: &CBCDecrypter).block_size() -> integer {
    return BLOCK_SIZE
}

export function (mutable c: &CBCDecrypter).crypt_blocks(dst: [byte], src: [byte]) {
    if src.length() % BLOCK_SIZE != 0 {
        panic("crypto/cipher: input not full blocks")
    }
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    fips140::record_approved()
    if src.length() == 0 {
        return
    }
    crypt_blocks_dec(&c.b, &c.iv, dst, src)
}

export function (x: &CBCDecrypter).set_iv(iv: [byte]) {
    if iv.length() != x.iv.length() {
        panic("cipher: incorrect length IV")
    }
    x.iv[..].copy_from(iv)
}

//go:linkname crypt_blocks_dec_generic crypto/internal/fips140/aes.cryptBlocksDecGeneric
function crypt_blocks_dec_generic(b: &Block, civ: &[byte; BLOCK_SIZE], dst: [byte], src: [byte]) {
    let mutable end = src.length()
    let mutable start = end - BLOCK_SIZE
    let mutable prev = start - BLOCK_SIZE
    let iv = *civ
    civ[..].copy_from(src[start..<end])
    while start >= 0 {
        decrypt_block(b, dst[start..<end], src[start..<end])
        if start > 0 {
            subtle::xor_bytes(dst[start..<end], dst[start..<end], src[prev..<start])
        } else {
            subtle::xor_bytes(dst[start..<end], dst[start..<end], iv[..])
        }
        end -= BLOCK_SIZE
        start -= BLOCK_SIZE
        prev -= BLOCK_SIZE
    }
}
