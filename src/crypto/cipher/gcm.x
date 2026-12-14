// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/gcm.go
module cipher

import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm
import crypto.internal.fips140.alias
import crypto.internal.fips140only
import crypto.subtle
import errors
import internal.byteorder

const GCM_BLOCK_SIZE = 16

const GCM_STANDARD_NONCE_SIZE = 12

const GCM_TAG_SIZE = 16

const GCM_MINIMUM_TAG_SIZE = 12

// new_gcm returns the given 128-bit, block cipher wrapped in Galois Counter Mode
// with the standard nonce length.
export function new_gcm(cipher: Block) -> (AEAD, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/cipher: use of GCM with arbitrary IVs is not allowed in FIPS 140-only mode, use NewGCMWithRandomNonce"))
    }
    return new_gcm_inner(cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
}

// new_gcm_with_nonce_size returns the given 128-bit, block cipher wrapped in Galois
// Counter Mode, which accepts nonces of the given length. The length must not
// be zero.
// Only use this function if you require compatibility with an existing
// cryptosystem that uses non-standard nonce lengths. All other users should use
// `new_gcm`, which is faster and more resistant to misuse.
export function new_gcm_with_nonce_size(cipher: Block, size: integer) -> (AEAD, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/cipher: use of GCM with arbitrary IVs is not allowed in FIPS 140-only mode, use NewGCMWithRandomNonce"))
    }
    return new_gcm_inner(cipher, size, GCM_TAG_SIZE)
}

// new_gcm_with_tag_size returns the given 128-bit, block cipher wrapped in Galois
// Counter Mode, which generates tags with the given length.
// Tag sizes between 12 and 16 bytes are allowed.
// Only use this function if you require compatibility with an existing
// cryptosystem that uses non-standard tag lengths. All other users should use
// `new_gcm`, which is more resistant to misuse.
export function new_gcm_with_tag_size(cipher: Block, tag_size: integer) -> (AEAD, Error) {
    if fips140only::enforced() {
        return (nil, errors::new("crypto/cipher: use of GCM with arbitrary IVs is not allowed in FIPS 140-only mode, use NewGCMWithRandomNonce"))
    }
    return new_gcm_inner(cipher, GCM_STANDARD_NONCE_SIZE, tag_size)
}

function new_gcm_inner(cipher: Block, nonce_size: integer, tag_size: integer) -> (AEAD, Error) {
    let (c, ok) = try_as<&aes::Block>(cipher)
    if not ok {
        if fips140only::enforced() {
            return (nil, errors::new("crypto/cipher: use of GCM with non-AES ciphers is not allowed in FIPS 140-only mode"))
        }
        return new_gcm_fallback(cipher, nonce_size, tag_size)
    }
    let (g, err) = gcm::new(c, nonce_size, tag_size)
    if err != nil {
        return (nil, err)
    }
    return (g, nil)
}

// new_gcm_with_random_nonce returns the given cipher wrapped in Galois Counter
// Mode, with randomly-generated nonces. The cipher must have been created by
// [crypto/aes.NewCipher].
// It generates a random 96-bit nonce, which is prepended to the ciphertext by Seal,
// and is extracted from the ciphertext by Open. The NonceSize of the AEAD is zero,
// while the Overhead is 28 bytes (the combination of nonce size and tag size).
// A given key MUST NOT be used to encrypt more than 2^32 messages, to limit the
// risk of a random nonce collision to negligible levels.
export function new_gcm_with_random_nonce(cipher: Block) -> (AEAD, Error) {
    let (c, ok) = try_as<&aes::Block>(cipher)
    if not ok {
        return (nil, errors::new("cipher: NewGCMWithRandomNonce requires aes.Block"))
    }
    let (g, err) = gcm::new(c, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (GcmWithRandomNonce { gcm: g }, nil)
}

struct GcmWithRandomNonce {
    export gcm: &gcm::GCM,
}

export function (g: GcmWithRandomNonce).nonce_size() -> integer {
    return 0
}

export function (g: GcmWithRandomNonce).overhead() -> integer {
    return GCM_STANDARD_NONCE_SIZE + GCM_TAG_SIZE
}

export function (g: GcmWithRandomNonce).seal(dst: [byte], mutable nonce: [byte], mutable plaintext: [byte], additional_data: [byte]) -> [byte] {
    if nonce.length() != 0 {
        panic("crypto/cipher: non-empty nonce passed to GCMWithRandomNonce")
    }
    let (ret, out) = slice_for_append(dst, GCM_STANDARD_NONCE_SIZE + plaintext.length() + GCM_TAG_SIZE)
    if alias::inexact_overlap(out, plaintext) {
        panic("crypto/cipher: invalid buffer overlap of output and input")
    }
    if alias::any_overlap(out, additional_data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    nonce = out[..<GCM_STANDARD_NONCE_SIZE]
    let ciphertext = out[GCM_STANDARD_NONCE_SIZE..]
    if alias::any_overlap(out, plaintext) {
        ciphertext.copy_from(plaintext)
        plaintext = ciphertext[..<plaintext.length()]
    }
    gcm::seal_with_random_nonce(g.gcm, nonce, ciphertext, plaintext, additional_data)
    return ret
}

export function (mutable g: GcmWithRandomNonce).open(dst: [byte], mutable nonce: [byte], mutable ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    if nonce.length() != 0 {
        panic("crypto/cipher: non-empty nonce passed to GCMWithRandomNonce")
    }
    if ciphertext.length() < GCM_STANDARD_NONCE_SIZE + GCM_TAG_SIZE {
        return (nil, err_open)
    }
    let (ret, out) = slice_for_append(dst, ciphertext.length() - GCM_STANDARD_NONCE_SIZE - GCM_TAG_SIZE)
    if alias::inexact_overlap(out, ciphertext) {
        panic("crypto/cipher: invalid buffer overlap of output and input")
    }
    if alias::any_overlap(out, additional_data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    if alias::any_overlap(out, ciphertext) {
        nonce = ([byte])::with_length(GCM_STANDARD_NONCE_SIZE)
        nonce.copy_from(ciphertext)
        out[..<ciphertext.length()].copy_from(ciphertext[GCM_STANDARD_NONCE_SIZE..])
        ciphertext = out[..<ciphertext.length() - GCM_STANDARD_NONCE_SIZE]
    } else {
        nonce = ciphertext[..<GCM_STANDARD_NONCE_SIZE]
        ciphertext = ciphertext[GCM_STANDARD_NONCE_SIZE..]
    }
    let (_, err) = g.gcm.open(out[..<0], nonce, ciphertext, additional_data)
    if err != nil {
        return (nil, err)
    }
    return (ret, nil)
}

// GcmAble is an interface implemented by ciphers that have a specific optimized
// implementation of GCM. crypto/aes doesn't use this anymore, and we'd like to
// eventually remove it.
interface GcmAble {
    function new_gcm(nonce_size: integer, tag_size: integer) -> (AEAD, Error)
}

function new_gcm_fallback(cipher: Block, nonce_size: integer, tag_size: integer) -> (AEAD, Error) {
    if tag_size < GCM_MINIMUM_TAG_SIZE or tag_size > GCM_BLOCK_SIZE {
        return (nil, errors::new("cipher: incorrect tag size given to GCM"))
    }
    if nonce_size <= 0 {
        return (nil, errors::new("cipher: the nonce can't have zero length"))
    }
    {
        let (cipher, ok) = try_as<GcmAble>(cipher)
        if ok {
            return cipher.new_gcm(nonce_size, tag_size)
        }
    }
    if cipher.block_size() != GCM_BLOCK_SIZE {
        return (nil, errors::new("cipher: NewGCM requires 128-bit block cipher"))
    }
    return (&GcmFallback { cipher: cipher, nonce_size_field: nonce_size, tag_size: tag_size }, nil)
}

// GcmFallback is only used for non-AES ciphers, which regrettably we
// theoretically support. It's a copy of the generic implementation from
// crypto/internal/fips140/aes/gcm/gcm_generic.go, refer to that file for more details.
struct GcmFallback {
    cipher: Block,
    nonce_size_field: integer,
    tag_size: integer,
}

export function (g: &GcmFallback).nonce_size() -> integer {
    return g.nonce_size_field
}

export function (g: &GcmFallback).overhead() -> integer {
    return g.tag_size
}

export function (g: &GcmFallback).seal(dst: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    if nonce.length() != g.nonce_size_field {
        panic("crypto/cipher: incorrect nonce length given to GCM")
    }
    if g.nonce_size_field == 0 {
        panic("crypto/cipher: incorrect GCM nonce size")
    }
    if plaintext.length() as uint64 > (((1 << 32) - 2) as uint64) * GCM_BLOCK_SIZE {
        panic("crypto/cipher: message too large for GCM")
    }
    let (ret, out) = slice_for_append(dst, plaintext.length() + g.tag_size)
    if alias::inexact_overlap(out, plaintext) {
        panic("crypto/cipher: invalid buffer overlap of output and input")
    }
    if alias::any_overlap(out, additional_data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    let mutable h: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    g.cipher.encrypt(h[..], h[..])
    derive_counter(&h, &counter, nonce)
    gcm_counter_crypt_generic(g.cipher, tag_mask[..], tag_mask[..], &counter)
    gcm_counter_crypt_generic(g.cipher, out, plaintext, &counter)
    let tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_auth(tag[..], &h, &tag_mask, out[..<plaintext.length()], additional_data)
    out[plaintext.length()..].copy_from(tag[..])
    return ret
}

let err_open = errors::new("cipher: message authentication failed")

export function (g: &GcmFallback).open(dst: [byte], nonce: [byte], mutable ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    if nonce.length() != g.nonce_size_field {
        panic("crypto/cipher: incorrect nonce length given to GCM")
    }
    if g.tag_size < GCM_MINIMUM_TAG_SIZE {
        panic("crypto/cipher: incorrect GCM tag size")
    }
    if ciphertext.length() < g.tag_size {
        return (nil, err_open)
    }
    if ciphertext.length() as uint64 > (((1 << 32) - 2) as uint64) * GCM_BLOCK_SIZE + (g.tag_size as uint64) {
        return (nil, err_open)
    }
    let (ret, out) = slice_for_append(dst, ciphertext.length() - g.tag_size)
    if alias::inexact_overlap(out, ciphertext) {
        panic("crypto/cipher: invalid buffer overlap of output and input")
    }
    if alias::any_overlap(out, additional_data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    let mutable h: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    g.cipher.encrypt(h[..], h[..])
    derive_counter(&h, &counter, nonce)
    gcm_counter_crypt_generic(g.cipher, tag_mask[..], tag_mask[..], &counter)
    let tag = ciphertext[ciphertext.length() - g.tag_size..]
    ciphertext = ciphertext[..<ciphertext.length() - g.tag_size]
    let expected_tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_auth(expected_tag[..], &h, &tag_mask, ciphertext, additional_data)
    if subtle::constant_time_compare(expected_tag[..<g.tag_size], tag) != 1 {
        out.clear()
        return (nil, err_open)
    }
    gcm_counter_crypt_generic(g.cipher, out, ciphertext, &counter)
    return (ret, nil)
}

function derive_counter(h: &[byte; GCM_BLOCK_SIZE], mutable counter: &[byte; GCM_BLOCK_SIZE], nonce: [byte]) {
    if nonce.length() == GCM_STANDARD_NONCE_SIZE {
        counter[..].copy_from(nonce)
        counter[GCM_BLOCK_SIZE - 1] = 1
    } else {
        let len_block = ([byte])::with_length(16)
        byteorder::be_put_uint64(len_block[8..], (nonce.length() as uint64) * 8)
        let j = gcm::ghash(h, nonce, len_block)
        counter[..].copy_from(j)
    }
}

function gcm_counter_crypt_generic(b: Block, mutable out: [byte], mutable src: [byte], counter: &[byte; GCM_BLOCK_SIZE]) {
    let mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    while src.length() >= GCM_BLOCK_SIZE {
        b.encrypt(mask[..], counter[..])
        gcm_inc32(counter)
        subtle::xor_bytes(out, src, mask[..])
        out = out[GCM_BLOCK_SIZE..]
        src = src[GCM_BLOCK_SIZE..]
    }
    if src.length() > 0 {
        b.encrypt(mask[..], counter[..])
        gcm_inc32(counter)
        subtle::xor_bytes(out, src, mask[..])
    }
}

function gcm_inc32(counter_block: &[byte; GCM_BLOCK_SIZE]) {
    let ctr = counter_block[counter_block.length() - 4..]
    byteorder::be_put_uint32(ctr, byteorder::be_uint32(ctr) + 1)
}

function gcm_auth(out: [byte], h: &[byte; GCM_BLOCK_SIZE], tag_mask: &[byte; GCM_BLOCK_SIZE], ciphertext: [byte], additional_data: [byte]) {
    let len_block = ([byte])::with_length(16)
    byteorder::be_put_uint64(len_block[..<8], (additional_data.length() as uint64) * 8)
    byteorder::be_put_uint64(len_block[8..], (ciphertext.length() as uint64) * 8)
    let s = gcm::ghash(h, additional_data, ciphertext, len_block)
    subtle::xor_bytes(out, s, tag_mask[..])
}

// slice_for_append takes a slice and a requested number of bytes. It returns a
// slice with the contents of the given slice followed by that many bytes and a
// second slice that aliases into it and contains only the extra bytes. If the
// original slice has sufficient capacity then no allocation is performed.
function slice_for_append(in: [byte], n: integer) -> ([byte], [byte]) {
    let mutable head: [byte] = nil
    let mutable tail: [byte] = nil
    {
        let total = in.length() + n
        if in.capacity() >= total {
            head = in[..<total]
        } else {
            head = ([byte])::with_length(total)
            head.copy_from(in)
        }
    }
    tail = head[in.length()..]
    return (head, tail)
}
