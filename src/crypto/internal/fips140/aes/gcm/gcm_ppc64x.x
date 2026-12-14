// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (ppc64le || ppc64) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm_ppc64x.go
module gcm

import crypto.internal.fips140.aes
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import crypto.internal.fips140deps.godebug
import crypto.internal.impl
import runtime
import unsafe as _

//go:linkname gcm_init crypto/internal/fips140/aes/gcm.gcmInit
//go:noescape
extern function gcm_init(product_table: &[byte; 256], h: [byte])

//go:linkname gcm_hash crypto/internal/fips140/aes/gcm.gcmHash
//go:noescape
extern function gcm_hash(output: [byte], product_table: &[byte; 256], inp: [byte], len: integer)

//go:linkname counter_crypt_asm crypto/internal/fips140/aes/gcm.counterCryptASM
extern function counter_crypt_asm(nr: integer, out: [byte], in: [byte], counter: &[byte; GCM_BLOCK_SIZE], key: &uint32)

//go:linkname supports_aesgcm crypto/internal/fips140/aes/gcm.supportsAESGCM
// The POWER architecture doesn't have a way to turn off AES-GCM support
// at runtime with GODEBUG=cpu.something=off, so introduce a new GODEBUG
// knob for that. It's intentionally only checked at init() time, to
// avoid the performance overhead of checking it every time.
let mutable supports_aesgcm = godebug::value("#ppc64gcm") != "off"

function init() {
    impl::register("gcm", "POWER8", &supports_aesgcm)
}

//go:linkname check_generic_is_expected crypto/internal/fips140/aes/gcm.checkGenericIsExpected
function check_generic_is_expected() {
    if supports_aesgcm {
        panic("gcm: internal error: using generic implementation despite hardware support")
    }
}

struct GcmPlatformData {
    product_table: [byte; 256],
}

//go:linkname init_gcm crypto/internal/fips140/aes/gcm.initGCM
function init_gcm(mutable g: &GCM) {
    if not supports_aesgcm {
        return
    }
    let hle = ([byte])::with_length(GCM_BLOCK_SIZE)
    aes::encrypt_block_internal(&g.cipher, hle, hle)
    let mutable h1: uint64 = 0
    let mutable h2: uint64 = 0
    if runtime::GOARCH == "ppc64le" {
        h1 = byteorder::le_uint64(hle[..<8])
        h2 = byteorder::le_uint64(hle[8..])
    } else {
        h1 = byteorder::be_uint64(hle[..<8])
        h2 = byteorder::be_uint64(hle[8..])
    }
    byteorder::be_put_uint64(hle[..<8], h1)
    byteorder::be_put_uint64(hle[8..], h2)
    gcm_init(&g.gcm_platform_data.product_table, hle)
}

//go:linkname derive_counter crypto/internal/fips140/aes/gcm.deriveCounter
// derive_counter computes the initial GCM counter state from the given nonce.
function derive_counter(mutable counter: &[byte; GCM_BLOCK_SIZE], nonce: [byte], product_table: &[byte; 256]) {
    if nonce.length() == GCM_STANDARD_NONCE_SIZE {
        counter[..].copy_from(nonce)
        counter[GCM_BLOCK_SIZE - 1] = 1
    } else {
        let mutable hash: [byte; 16] = ([byte; 16])::zero()
        padded_ghash(&hash, nonce, product_table)
        let lens = gcm_lengths(0, (nonce.length() as uint64) * 8)
        padded_ghash(&hash, lens[..], product_table)
        counter[..].copy_from(hash[..])
    }
}

//go:linkname counter_crypt crypto/internal/fips140/aes/gcm.counterCrypt
// counter_crypt encrypts in using AES in counter mode and places the result
// into out. counter is the initial count value and will be updated with the next
// count value. The length of out must be greater than or equal to the length
// of in.
// counterCryptASM implements counterCrypt which then allows the loop to
// be unrolled and optimized.
function counter_crypt(b: &aes::Block, out: [byte], in: [byte], counter: &[byte; GCM_BLOCK_SIZE]) {
    let mutable enc = aes::encryption_key_schedule(b)
    let rounds = enc.length() / 4 - 1
    counter_crypt_asm(rounds, out, in, counter, &enc[0])
}

//go:linkname padded_ghash crypto/internal/fips140/aes/gcm.paddedGHASH
// padded_ghash pads data with zeroes until its length is a multiple of
// 16-bytes. It then calculates a new value for hash using the ghash
// algorithm.
function padded_ghash(hash: &[byte; 16], mutable data: [byte], product_table: &[byte; 256]) {
    {
        let siz = data.length() - data.length() % GCM_BLOCK_SIZE
        if siz > 0 {
            gcm_hash(hash[..], product_table, data[..], siz)
            data = data[siz..]
        }
    }
    if data.length() > 0 {
        let s: [byte; 16] = ([byte; 16])::zero()
        s[..].copy_from(data)
        gcm_hash(hash[..], product_table, s[..], s.length())
    }
}

// auth calculates GHASH(ciphertext, additionalData), masks the result with
// tagMask and writes the result to out.
function auth(mutable out: [byte], ciphertext: [byte], aad: [byte], tag_mask: &[byte; GCM_TAG_SIZE], product_table: &[byte; 256]) {
    let mutable hash: [byte; 16] = ([byte; 16])::zero()
    padded_ghash(&hash, aad, product_table)
    padded_ghash(&hash, ciphertext, product_table)
    let lens = gcm_lengths((aad.length() as uint64) * 8, (ciphertext.length() as uint64) * 8)
    padded_ghash(&hash, lens[..], product_table)
    out.copy_from(hash[..])
    for i in 0..<out.length() {
        out[i] ^= tag_mask[i]
    }
}

function seal(out: [byte], mutable g: &GCM, nonce: [byte], plaintext: [byte], data: [byte]) {
    if not supports_aesgcm {
        seal_generic(out, g, nonce, plaintext, data)
        return
    }
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    derive_counter(&counter, nonce, &g.gcm_platform_data.product_table)
    aes::encrypt_block_internal(&g.cipher, tag_mask[..], counter[..])
    gcm_inc32(&counter)
    counter_crypt(&g.cipher, out, plaintext, &counter)
    auth(out[plaintext.length()..], out[..<plaintext.length()], data, &tag_mask, &g.gcm_platform_data.product_table)
}

function open(out: [byte], mutable g: &GCM, nonce: [byte], mutable ciphertext: [byte], data: [byte]) -> Error {
    if not supports_aesgcm {
        return open_generic(out, g, nonce, ciphertext, data)
    }
    let tag = ciphertext[ciphertext.length() - g.tag_size..]
    ciphertext = ciphertext[..<ciphertext.length() - g.tag_size]
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    derive_counter(&counter, nonce, &g.gcm_platform_data.product_table)
    aes::encrypt_block_internal(&g.cipher, tag_mask[..], counter[..])
    gcm_inc32(&counter)
    let expected_tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    auth(expected_tag[..], ciphertext, data, &tag_mask, &g.gcm_platform_data.product_table)
    if subtle::constant_time_compare(expected_tag[..<g.tag_size], tag) != 1 {
        return err_open
    }
    counter_crypt(&g.cipher, out, ciphertext, &counter)
    return nil
}

//go:linkname gcm_lengths crypto/internal/fips140/aes/gcm.gcmLengths
function gcm_lengths(len0: uint64, len1: uint64) -> [byte; 16] {
    return ([byte; 16]) { (len0 >> 56) as byte, (len0 >> 48) as byte, (len0 >> 40) as byte, (len0 >> 32) as byte, (len0 >> 24) as byte, (len0 >> 16) as byte, (len0 >> 8) as byte, len0 as byte, (len1 >> 56) as byte, (len1 >> 48) as byte, (len1 >> 40) as byte, (len1 >> 32) as byte, (len1 >> 24) as byte, (len1 >> 16) as byte, (len1 >> 8) as byte, len1 as byte }
}
