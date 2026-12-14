// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm_generic.go
module gcm

import crypto.internal.fips140.aes
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import unsafe as _

//go:linkname seal_generic crypto/internal/fips140/aes/gcm.sealGeneric
function seal_generic(out: [byte], mutable g: &GCM, nonce: [byte], plaintext: [byte], additional_data: [byte]) {
    let mutable h: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    aes::encrypt_block_internal(&g.cipher, h[..], h[..])
    derive_counter_generic(&h, &counter, nonce)
    gcm_counter_crypt_generic(&g.cipher, tag_mask[..], tag_mask[..], &counter)
    gcm_counter_crypt_generic(&g.cipher, out, plaintext, &counter)
    let tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_auth_generic(tag[..], &h, &tag_mask, out[..<plaintext.length()], additional_data)
    out[plaintext.length()..].copy_from(tag[..])
}

//go:linkname open_generic crypto/internal/fips140/aes/gcm.openGeneric
function open_generic(out: [byte], mutable g: &GCM, nonce: [byte], mutable ciphertext: [byte], additional_data: [byte]) -> Error {
    let mutable h: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    aes::encrypt_block_internal(&g.cipher, h[..], h[..])
    derive_counter_generic(&h, &counter, nonce)
    gcm_counter_crypt_generic(&g.cipher, tag_mask[..], tag_mask[..], &counter)
    let tag = ciphertext[ciphertext.length() - g.tag_size..]
    ciphertext = ciphertext[..<ciphertext.length() - g.tag_size]
    let expected_tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_auth_generic(expected_tag[..], &h, &tag_mask, ciphertext, additional_data)
    if subtle::constant_time_compare(expected_tag[..<g.tag_size], tag) != 1 {
        return err_open
    }
    gcm_counter_crypt_generic(&g.cipher, out, ciphertext, &counter)
    return nil
}

//go:linkname derive_counter_generic crypto/internal/fips140/aes/gcm.deriveCounterGeneric
// derive_counter_generic computes the initial GCM counter state from the given nonce.
// See NIST SP 800-38D, section 7.1. This assumes that counter is filled with
// zeros on entry.
function derive_counter_generic(h: &[byte; GCM_BLOCK_SIZE], mutable counter: &[byte; GCM_BLOCK_SIZE], nonce: [byte]) {
    if nonce.length() == GCM_STANDARD_NONCE_SIZE {
        counter[..].copy_from(nonce)
        counter[GCM_BLOCK_SIZE - 1] = 1
    } else {
        let len_block = ([byte])::with_length(16)
        byteorder::be_put_uint64(len_block[8..], (nonce.length() as uint64) * 8)
        ghash_inner(counter, h, nonce, len_block)
    }
}

//go:linkname gcm_counter_crypt_generic crypto/internal/fips140/aes/gcm.gcmCounterCryptGeneric
// gcm_counter_crypt_generic encrypts src using AES in counter mode with 32-bit
// wrapping (which is different from AES-CTR) and places the result into out.
// counter is the initial value and will be updated with the next value.
function gcm_counter_crypt_generic(b: &aes::Block, mutable out: [byte], mutable src: [byte], counter: &[byte; GCM_BLOCK_SIZE]) {
    let mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    while src.length() >= GCM_BLOCK_SIZE {
        aes::encrypt_block_internal(b, mask[..], counter[..])
        gcm_inc32(counter)
        subtle::xor_bytes(out, src, mask[..])
        out = out[GCM_BLOCK_SIZE..]
        src = src[GCM_BLOCK_SIZE..]
    }
    if src.length() > 0 {
        aes::encrypt_block_internal(b, mask[..], counter[..])
        gcm_inc32(counter)
        subtle::xor_bytes(out, src, mask[..])
    }
}

//go:linkname gcm_inc32 crypto/internal/fips140/aes/gcm.gcmInc32
// gcm_inc32 treats the final four bytes of counterBlock as a big-endian value
// and increments it.
function gcm_inc32(counter_block: &[byte; GCM_BLOCK_SIZE]) {
    let ctr = counter_block[counter_block.length() - 4..]
    byteorder::be_put_uint32(ctr, byteorder::be_uint32(ctr) + 1)
}

//go:linkname gcm_auth_generic crypto/internal/fips140/aes/gcm.gcmAuthGeneric
// gcm_auth_generic calculates GHASH(additionalData, ciphertext), masks the result
// with tagMask and writes the result to out.
function gcm_auth_generic(out: [byte], h: &[byte; GCM_BLOCK_SIZE], tag_mask: &[byte; GCM_BLOCK_SIZE], ciphertext: [byte], additional_data: [byte]) {
    check_generic_is_expected()
    let len_block = ([byte])::with_length(16)
    byteorder::be_put_uint64(len_block[..<8], (additional_data.length() as uint64) * 8)
    byteorder::be_put_uint64(len_block[8..], (ciphertext.length() as uint64) * 8)
    let mutable s: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    ghash_inner(&s, h, additional_data, ciphertext, len_block)
    subtle::xor_bytes(out, s[..], tag_mask[..])
}
