// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Cipher block chaining (CBC) mode.
// CBC provides confidentiality by xoring (chaining) each plaintext block
// with the previous ciphertext block before applying the block cipher.
// See NIST SP 800-38A, pp 10-11

// Translated from go1.27.5 src/crypto/cipher/cbc.go
module cipher

import bytes
import crypto.internal.fips140.aes
import crypto.internal.fips140.alias
import crypto.internal.fips140only
import crypto.subtle

struct Cbc {
    b: Block,
    block_size_field: integer,
    iv: [byte],
    tmp: [byte],
}

function new_cbc(b: Block, iv: [byte]) -> &Cbc {
    return &Cbc { b: b, block_size_field: b.block_size(), iv: bytes::clone(iv), tmp: ([byte])::with_length(b.block_size()) }
}

type CbcEncrypter = Cbc

// CbcEncAble is an interface implemented by ciphers that have a specific
// optimized implementation of CBC encryption. crypto/aes doesn't use this
// anymore, and we'd like to eventually remove it.
interface CbcEncAble {
    function new_cbc_encrypter(iv: [byte]) -> BlockMode
}

// new_cbc_encrypter returns a BlockMode which encrypts in cipher block chaining
// mode, using the given Block. The length of iv must be the same as the
// Block's block size.
export function new_cbc_encrypter(b: Block, iv: [byte]) -> BlockMode {
    if iv.length() != b.block_size() {
        panic("cipher.NewCBCEncrypter: IV length must equal block size")
    }
    {
        let (b, ok) = try_as<&aes::Block>(b)
        if ok {
            return aes::new_cbc_encrypter(b, iv as [byte; 16])
        }
    }
    if fips140only::enforced() {
        panic("crypto/cipher: use of CBC with non-AES ciphers is not allowed in FIPS 140-only mode")
    }
    {
        let (cbc, ok) = try_as<CbcEncAble>(b)
        if ok {
            return cbc.new_cbc_encrypter(iv)
        }
    }
    return new_cbc(b, iv) as &CbcEncrypter
}

// new_cbc_generic_encrypter returns a BlockMode which encrypts in cipher block chaining
// mode, using the given Block. The length of iv must be the same as the
// Block's block size. This always returns the generic non-asm encrypter for use
// in fuzz testing.
function new_cbc_generic_encrypter(b: Block, iv: [byte]) -> BlockMode {
    if iv.length() != b.block_size() {
        panic("cipher.NewCBCEncrypter: IV length must equal block size")
    }
    return new_cbc(b, iv) as &CbcEncrypter
}

export function (x: &CbcEncrypter).block_size() -> integer {
    return x.block_size_field
}

export function (x: &CbcEncrypter).crypt_blocks(mutable dst: [byte], mutable src: [byte]) {
    if src.length() % x.block_size_field != 0 {
        panic("crypto/cipher: input not full blocks")
    }
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    {
        let (_, ok) = try_as<&aes::Block>(x.b)
        if ok {
            panic("crypto/cipher: internal error: generic CBC used with AES")
        }
    }
    let mutable iv = x.iv
    while src.length() > 0 {
        subtle::xor_bytes(dst[..<x.block_size_field], src[..<x.block_size_field], iv)
        x.b.encrypt(dst[..<x.block_size_field], dst[..<x.block_size_field])
        iv = dst[..<x.block_size_field]
        src = src[x.block_size_field..]
        dst = dst[x.block_size_field..]
    }
    x.iv.copy_from(iv)
}

export function (x: &CbcEncrypter).set_iv(iv: [byte]) {
    if iv.length() != x.iv.length() {
        panic("cipher: incorrect length IV")
    }
    x.iv.copy_from(iv)
}

type CbcDecrypter = Cbc

// CbcDecAble is an interface implemented by ciphers that have a specific
// optimized implementation of CBC decryption. crypto/aes doesn't use this
// anymore, and we'd like to eventually remove it.
interface CbcDecAble {
    function new_cbc_decrypter(iv: [byte]) -> BlockMode
}

// new_cbc_decrypter returns a BlockMode which decrypts in cipher block chaining
// mode, using the given Block. The length of iv must be the same as the
// Block's block size and must match the iv used to encrypt the data.
export function new_cbc_decrypter(b: Block, iv: [byte]) -> BlockMode {
    if iv.length() != b.block_size() {
        panic("cipher.NewCBCDecrypter: IV length must equal block size")
    }
    {
        let (b, ok) = try_as<&aes::Block>(b)
        if ok {
            return aes::new_cbc_decrypter(b, iv as [byte; 16])
        }
    }
    if fips140only::enforced() {
        panic("crypto/cipher: use of CBC with non-AES ciphers is not allowed in FIPS 140-only mode")
    }
    {
        let (cbc, ok) = try_as<CbcDecAble>(b)
        if ok {
            return cbc.new_cbc_decrypter(iv)
        }
    }
    return new_cbc(b, iv) as &CbcDecrypter
}

// new_cbc_generic_decrypter returns a BlockMode which encrypts in cipher block chaining
// mode, using the given Block. The length of iv must be the same as the
// Block's block size. This always returns the generic non-asm decrypter for use in
// fuzz testing.
function new_cbc_generic_decrypter(b: Block, iv: [byte]) -> BlockMode {
    if iv.length() != b.block_size() {
        panic("cipher.NewCBCDecrypter: IV length must equal block size")
    }
    return new_cbc(b, iv) as &CbcDecrypter
}

export function (x: &CbcDecrypter).block_size() -> integer {
    return x.block_size_field
}

export function (mutable x: &CbcDecrypter).crypt_blocks(dst: [byte], src: [byte]) {
    if src.length() % x.block_size_field != 0 {
        panic("crypto/cipher: input not full blocks")
    }
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    {
        let (_, ok) = try_as<&aes::Block>(x.b)
        if ok {
            panic("crypto/cipher: internal error: generic CBC used with AES")
        }
    }
    if src.length() == 0 {
        return
    }
    let mutable end = src.length()
    let mutable start = end - x.block_size_field
    let mutable prev = start - x.block_size_field
    x.tmp.copy_from(src[start..<end])
    while start > 0 {
        x.b.decrypt(dst[start..<end], src[start..<end])
        subtle::xor_bytes(dst[start..<end], dst[start..<end], src[prev..<start])
        end = start
        start = prev
        prev -= x.block_size_field
    }
    x.b.decrypt(dst[start..<end], src[start..<end])
    subtle::xor_bytes(dst[start..<end], dst[start..<end], x.iv)
    (x.iv, x.tmp) = (x.tmp, x.iv)
}

export function (x: &CbcDecrypter).set_iv(iv: [byte]) {
    if iv.length() != x.iv.length() {
        panic("cipher: incorrect length IV")
    }
    x.iv.copy_from(iv)
}
