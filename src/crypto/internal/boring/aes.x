// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto && linux && (amd64 || arm64) && !android && !msan

// Translated from go1.27.5 src/crypto/internal/boring/aes.go
module boring

import "C" as c
import bytes
import crypto.cipher
import errors
import runtime
import slices
import strconv
import unsafe

type AesKeySizeError = integer

export function (k: AesKeySizeError).error() -> string {
    return "crypto/aes: invalid key size " + strconv::itoa(k as integer)
}

const AES_BLOCK_SIZE = 16

struct AesCipher {
    key: [byte],
    enc: c::GO_AES_KEY,
    dec: c::GO_AES_KEY,
}

interface ExtraModes {
    function new_cbc_encrypter(iv: [byte]) -> cipher::BlockMode
    function new_cbc_decrypter(iv: [byte]) -> cipher::BlockMode
    function new_ctr(iv: [byte]) -> cipher::Stream
    function new_gcm(nonce_size: integer, tag_size: integer) -> (cipher::AEAD, Error)
}

export function new_aes_cipher(key: [byte]) -> (cipher::Block, Error) {
    let mutable c = &AesCipher { key: bytes::clone(key) }
    if c::goboringcrypto_aes_set_decrypt_key((*c::uint8_t)((&c.key[0]) as unsafe::Pointer), c::uint_val(8 * c.key.length()), &c.dec) != 0 or c::goboringcrypto_aes_set_encrypt_key((*c::uint8_t)((&c.key[0]) as unsafe::Pointer), c::uint_val(8 * c.key.length()), &c.enc) != 0 {
        return (nil, key.length() as AesKeySizeError)
    }
    return (c, nil)
}

export function (c: &AesCipher).block_size() -> integer {
    return AES_BLOCK_SIZE
}

export function (mutable c: &AesCipher).encrypt(mutable dst: [byte], mutable src: [byte]) {
    if inexact_overlap(dst, src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    if src.length() < AES_BLOCK_SIZE {
        panic("crypto/aes: input not full block")
    }
    if dst.length() < AES_BLOCK_SIZE {
        panic("crypto/aes: output not full block")
    }
    c::goboringcrypto_aes_encrypt((*c::uint8_t)((&src[0]) as unsafe::Pointer), (*c::uint8_t)((&dst[0]) as unsafe::Pointer), &c.enc)
}

export function (mutable c: &AesCipher).decrypt(mutable dst: [byte], mutable src: [byte]) {
    if inexact_overlap(dst, src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    if src.length() < AES_BLOCK_SIZE {
        panic("crypto/aes: input not full block")
    }
    if dst.length() < AES_BLOCK_SIZE {
        panic("crypto/aes: output not full block")
    }
    c::goboringcrypto_aes_decrypt((*c::uint8_t)((&src[0]) as unsafe::Pointer), (*c::uint8_t)((&dst[0]) as unsafe::Pointer), &c.dec)
}

struct AesCBC {
    key: &c::GO_AES_KEY,
    mode: c::Int,
    iv: [byte; AES_BLOCK_SIZE],
}

export function (x: &AesCBC).block_size() -> integer {
    return AES_BLOCK_SIZE
}

export function (mutable x: &AesCBC).crypt_blocks(mutable dst: [byte], mutable src: [byte]) {
    if inexact_overlap(dst, src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    if src.length() % AES_BLOCK_SIZE != 0 {
        panic("crypto/cipher: input not full blocks")
    }
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if src.length() > 0 {
        c::goboringcrypto_aes_cbc_encrypt((*c::uint8_t)((&src[0]) as unsafe::Pointer), (*c::uint8_t)((&dst[0]) as unsafe::Pointer), c::size_t(src.length()), x.key, (*c::uint8_t)((&x.iv[0]) as unsafe::Pointer), x.mode)
    }
}

export function (x: &AesCBC).set_iv(iv: [byte]) {
    if iv.length() != AES_BLOCK_SIZE {
        panic("cipher: incorrect length IV")
    }
    x.iv[..].copy_from(iv)
}

export function (mutable c: &AesCipher).new_cbc_encrypter(iv: [byte]) -> cipher::BlockMode {
    let x = &AesCBC { key: &c.enc, mode: c::go_aes_encrypt }
    x.iv[..].copy_from(iv)
    return x
}

export function (mutable c: &AesCipher).new_cbc_decrypter(iv: [byte]) -> cipher::BlockMode {
    let x = &AesCBC { key: &c.dec, mode: c::go_aes_decrypt }
    x.iv[..].copy_from(iv)
    return x
}

struct AesCTR {
    key: &c::GO_AES_KEY,
    iv: [byte; AES_BLOCK_SIZE],
    num: c::Uint,
    ecount_buf: [c::Uint8_t; 16],
}

export function (mutable x: &AesCTR).xor_key_stream(mutable dst: [byte], mutable src: [byte]) {
    if inexact_overlap(dst, src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if src.length() == 0 {
        return
    }
    c::goboringcrypto_aes_ctr128_encrypt((*c::uint8_t)((&src[0]) as unsafe::Pointer), (*c::uint8_t)((&dst[0]) as unsafe::Pointer), c::size_t(src.length()), x.key, (*c::uint8_t)((&x.iv[0]) as unsafe::Pointer), &x.ecount_buf[0], &x.num)
}

export function (mutable c: &AesCipher).new_ctr(iv: [byte]) -> cipher::Stream {
    let x = &AesCTR { key: &c.enc }
    x.iv[..].copy_from(iv)
    return x
}

struct AesGCM {
    ctx: c::GO_EVP_AEAD_CTX,
    aead: &c::GO_EVP_AEAD,
}

const GCM_BLOCK_SIZE = 16

const GCM_TAG_SIZE = 16

const GCM_STANDARD_NONCE_SIZE = 12

type AesNonceSizeError = integer

export function (n: AesNonceSizeError).error() -> string {
    return "crypto/aes: invalid GCM nonce size " + strconv::itoa(n as integer)
}

struct NoGCM {
    export block: cipher::Block,
}

export function (self_recv: NoGCM).block_size() -> integer {
    return self_recv.block.block_size()
}

export function (self_recv: NoGCM).decrypt(dst: [byte], src: [byte]) {
    self_recv.block.decrypt(dst, src)
}

export function (self_recv: NoGCM).encrypt(dst: [byte], src: [byte]) {
    self_recv.block.encrypt(dst, src)
}

export function (mutable c: &AesCipher).new_gcm(nonce_size: integer, tag_size: integer) -> (cipher::AEAD, Error) {
    if nonce_size != GCM_STANDARD_NONCE_SIZE and tag_size != GCM_TAG_SIZE {
        return (nil, errors::new("crypto/aes: GCM tag and nonce sizes can't be non-standard at the same time"))
    }
    if nonce_size != GCM_STANDARD_NONCE_SIZE {
        return cipher::new_gcm_with_nonce_size(&NoGCM { block: c }, nonce_size)
    }
    if tag_size != GCM_TAG_SIZE {
        return cipher::new_gcm_with_tag_size(&NoGCM { block: c }, tag_size)
    }
    return c.new_gcm_inner(0)
}

export const VERSION_TLS12 = 0x0303

export const VERSION_TLS13 = 0x0304

export function new_gcmtls(c: cipher::Block) -> (cipher::AEAD, Error) {
    return (assert_as<&AesCipher>(c)).new_gcm_inner(VERSION_TLS12)
}

export function new_gcmtls13(c: cipher::Block) -> (cipher::AEAD, Error) {
    return (assert_as<&AesCipher>(c)).new_gcm_inner(VERSION_TLS13)
}

function (mutable c: &AesCipher).new_gcm_inner(tls_version: uint16) -> (cipher::AEAD, Error) {
    let mutable aead: &c::GO_EVP_AEAD = any::zero()
    when c.key.length() * 8 is {
        128 => {
            when tls_version is {
                VERSION_TLS12 => {
                    aead = c::goboringcrypto_evp_aead_aes_128_gcm_tls12()
                }
                VERSION_TLS13 => {
                    aead = c::goboringcrypto_evp_aead_aes_128_gcm_tls13()
                }
                _ => {
                    aead = c::goboringcrypto_evp_aead_aes_128_gcm()
                }
            }
        }
        256 => {
            when tls_version is {
                VERSION_TLS12 => {
                    aead = c::goboringcrypto_evp_aead_aes_256_gcm_tls12()
                }
                VERSION_TLS13 => {
                    aead = c::goboringcrypto_evp_aead_aes_256_gcm_tls13()
                }
                _ => {
                    aead = c::goboringcrypto_evp_aead_aes_256_gcm()
                }
            }
        }
        _ => {
            return cipher::new_gcm_with_nonce_size(&NoGCM { block: c }, GCM_STANDARD_NONCE_SIZE)
        }
    }
    let mutable g = &AesGCM { aead: aead }
    if c::goboringcrypto_evp_aead_ctx_init(&g.ctx, aead, (*c::uint8_t)((&c.key[0]) as unsafe::Pointer), c::size_t(c.key.length()), c::go_evp_aead_default_tag_length, nil) == 0 {
        return (nil, fail("EVP_AEAD_CTX_init"))
    }
    runtime::set_finalizer(g, (&AesGCM)::finalize)
    if g.nonce_size() != GCM_STANDARD_NONCE_SIZE {
        panic("boringcrypto: internal confusion about nonce size")
    }
    if g.overhead() != GCM_TAG_SIZE {
        panic("boringcrypto: internal confusion about tag size")
    }
    return (g, nil)
}

function (mutable g: &AesGCM).finalize() {
    c::goboringcrypto_evp_aead_ctx_cleanup(&g.ctx)
}

export function (g: &AesGCM).nonce_size() -> integer {
    return c::goboringcrypto_evp_aead_nonce_length(g.aead) as integer
}

export function (g: &AesGCM).overhead() -> integer {
    return c::goboringcrypto_evp_aead_max_overhead(g.aead) as integer
}

// base returns the address of the underlying array in b,
// being careful not to panic when b has zero length.
function base(mutable b: [byte]) -> &c::Uint8_t {
    if b.length() == 0 {
        return nil
    }
    return (*c::uint8_t)((&b[0]) as unsafe::Pointer)
}

export function (mutable g: &AesGCM).seal(mutable dst: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    if nonce.length() != GCM_STANDARD_NONCE_SIZE {
        panic("cipher: incorrect nonce length given to GCM")
    }
    if plaintext.length() as uint64 > ((1 << 32) - 2) * AES_BLOCK_SIZE or plaintext.length() + GCM_TAG_SIZE < plaintext.length() {
        panic("cipher: message too large for GCM")
    }
    if dst.length() + plaintext.length() + GCM_TAG_SIZE < dst.length() {
        panic("cipher: message too large for buffer")
    }
    let n = dst.length()
    dst = slices::grow(dst, plaintext.length() + GCM_TAG_SIZE)
    dst = dst[..<n + plaintext.length() + GCM_TAG_SIZE]
    if inexact_overlap(dst[n..], plaintext) {
        panic("cipher: invalid buffer overlap")
    }
    let out_len = c::size_t(plaintext.length() + GCM_TAG_SIZE)
    let ok = c::evp_aead_ctx_seal_wrapper(&g.ctx, (*c::uint8_t)((&dst[n]) as unsafe::Pointer), out_len, base(nonce), c::size_t(nonce.length()), base(plaintext), c::size_t(plaintext.length()), base(additional_data), c::size_t(additional_data.length()))
    runtime::keep_alive(g)
    if ok == 0 {
        panic(fail("EVP_AEAD_CTX_seal"))
    }
    return dst[..<n + (out_len as integer)]
}

let err_open = errors::new("cipher: message authentication failed")

export function (mutable g: &AesGCM).open(mutable dst: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    if nonce.length() != GCM_STANDARD_NONCE_SIZE {
        panic("cipher: incorrect nonce length given to GCM")
    }
    if ciphertext.length() < GCM_TAG_SIZE {
        return (nil, err_open)
    }
    if ciphertext.length() as uint64 > ((1 << 32) - 2) * AES_BLOCK_SIZE + GCM_TAG_SIZE {
        return (nil, err_open)
    }
    let n = dst.length()
    while dst.capacity() < n + ciphertext.length() - GCM_TAG_SIZE {
        dst = dst[..<dst.capacity()].appending(0)
    }
    dst = dst[..<n + ciphertext.length() - GCM_TAG_SIZE]
    if inexact_overlap(dst[n..], ciphertext) {
        panic("cipher: invalid buffer overlap")
    }
    let out_len = c::size_t(ciphertext.length() - GCM_TAG_SIZE)
    let ok = c::evp_aead_ctx_open_wrapper(&g.ctx, base(dst[n..]), out_len, base(nonce), c::size_t(nonce.length()), base(ciphertext), c::size_t(ciphertext.length()), base(additional_data), c::size_t(additional_data.length()))
    runtime::keep_alive(g)
    if ok == 0 {
        return (nil, err_open)
    }
    return (dst[..<n + (out_len as integer)], nil)
}

function any_overlap(mutable x: [byte], mutable y: [byte]) -> boolean {
    return x.length() > 0 and y.length() > 0 and (&x[0]) as unsafe::Pointer as uintptr <= (&y[y.length() - 1]) as unsafe::Pointer as uintptr and (&y[0]) as unsafe::Pointer as uintptr <= (&x[x.length() - 1]) as unsafe::Pointer as uintptr
}

function inexact_overlap(mutable x: [byte], mutable y: [byte]) -> boolean {
    if x.length() == 0 or y.length() == 0 or &x[0] == &y[0] {
        return false
    }
    return any_overlap(x, y)
}
