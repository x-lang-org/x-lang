// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm_s390x.go
module gcm

import crypto.internal.fips140.aes
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//go:linkname use_ghash crypto/internal/fips140/aes/gcm.useGHASH
// Keep in sync with crypto/tls.hasAESGCMHardwareSupport.
let mutable use_ghash = cpu::s390_x_has_aes and cpu::s390_x_has_aesctr and cpu::s390_x_has_ghash

//go:linkname use_gcm crypto/internal/fips140/aes/gcm.useGCM
let mutable use_gcm = use_ghash and cpu::s390_x_has_aesgcm

function init() {
    impl::register("gcm", "CPACF/KIMD", &use_ghash)
    impl::register("gcm", "CPACF/KMA", &use_gcm)
}

//go:linkname check_generic_is_expected crypto/internal/fips140/aes/gcm.checkGenericIsExpected
function check_generic_is_expected() {
    if use_ghash or use_gcm {
        panic("gcm: internal error: using generic implementation despite hardware support")
    }
}

//go:linkname gcm_lengths crypto/internal/fips140/aes/gcm.gcmLengths
// gcm_lengths writes len0 || len1 as big-endian values to a 16-byte array.
function gcm_lengths(len0: uint64, len1: uint64) -> [byte; 16] {
    let v = ([byte; 16])::zero()
    byteorder::be_put_uint64(v[0..], len0)
    byteorder::be_put_uint64(v[8..], len1)
    return v
}

// GcmHashKey represents the 16-byte hash key required by the GHASH algorithm.
type GcmHashKey = [byte; 16]

struct GcmPlatformData {
    hash_key: GcmHashKey,
}

//go:linkname init_gcm crypto/internal/fips140/aes/gcm.initGCM
function init_gcm(mutable g: &GCM) {
    if not use_gcm and not use_ghash {
        return
    }
    aes::encrypt_block_internal(&g.cipher, g.gcm_platform_data.hash_key[..], g.gcm_platform_data.hash_key[..])
}

//go:linkname ghash_asm crypto/internal/fips140/aes/gcm.ghashAsm
// ghash_asm uses the GHASH algorithm to hash data with the given key. The initial
// hash value is given by hash which will be updated with the new hash value.
// The length of data must be a multiple of 16-bytes.
//go:noescape
extern function ghash_asm(key: &GcmHashKey, hash: &[byte; 16], data: [byte])

//go:linkname padded_ghash crypto/internal/fips140/aes/gcm.paddedGHASH
// padded_ghash pads data with zeroes until its length is a multiple of
// 16-bytes. It then calculates a new value for hash using the GHASH algorithm.
function padded_ghash(hash_key: &GcmHashKey, hash: &[byte; 16], mutable data: [byte]) {
    let siz = data.length() & ~0xf
    if siz > 0 {
        ghash_asm(hash_key, hash, data[..<siz])
        data = data[siz..]
    }
    if data.length() > 0 {
        let s: [byte; 16] = ([byte; 16])::zero()
        s[..].copy_from(data)
        ghash_asm(hash_key, hash, s[..])
    }
}

//go:linkname crypt_blocks_gcm crypto/internal/fips140/aes/gcm.cryptBlocksGCM
// crypt_blocks_gcm encrypts src using AES in counter mode using the given
// function code and key. The rightmost 32-bits of the counter are incremented
// between each block as required by the GCM spec. The initial counter value
// is given by cnt, which is updated with the value of the next counter value
// to use.
// The lengths of both dst and buf must be greater than or equal to the length
// of src. buf may be partially or completely overwritten during the execution
// of the function.
//go:noescape
extern function crypt_blocks_gcm(fn: integer, key: [byte], dst: [byte], src: [byte], buf: [byte], cnt: &[byte; GCM_BLOCK_SIZE])

//go:linkname counter_crypt crypto/internal/fips140/aes/gcm.counterCrypt
// counter_crypt encrypts src using AES in counter mode and places the result
// into dst. cnt is the initial count value and will be updated with the next
// count value. The length of dst must be greater than or equal to the length
// of src.
function counter_crypt(mutable g: &GCM, mutable dst: [byte], mutable src: [byte], cnt: &[byte; GCM_BLOCK_SIZE]) {
    let ctrbuf: [byte; 2048] = ([byte; 2048])::zero()
    let srcbuf: [byte; 2048] = ([byte; 2048])::zero()
    while src.length() >= 16 {
        let mutable siz = src.length()
        if src.length() > ctrbuf.length() {
            siz = ctrbuf.length()
        }
        siz &= ~0xf
        srcbuf[..].copy_from(src[..<siz])
        crypt_blocks_gcm(aes::block_function(&g.cipher), aes::block_key(&g.cipher), dst[..<siz], srcbuf[..<siz], ctrbuf[..], cnt)
        src = src[siz..]
        dst = dst[siz..]
    }
    if src.length() > 0 {
        let x: [byte; 16] = ([byte; 16])::zero()
        aes::encrypt_block_internal(&g.cipher, x[..], cnt[..])
        for i in 0..<src.length() {
            dst[i] = src[i] ^ x[i]
        }
        gcm_inc32(cnt)
    }
}

//go:linkname derive_counter crypto/internal/fips140/aes/gcm.deriveCounter
// derive_counter computes the initial GCM counter state from the given nonce.
// See NIST SP 800-38D, section 7.1 and deriveCounterGeneric in gcm_generic.go.
function derive_counter(h: &GcmHashKey, mutable counter: &[byte; GCM_BLOCK_SIZE], nonce: [byte]) {
    if nonce.length() == GCM_STANDARD_NONCE_SIZE {
        counter[..].copy_from(nonce)
        counter[GCM_BLOCK_SIZE - 1] = 1
    } else {
        let mutable hash: [byte; 16] = ([byte; 16])::zero()
        padded_ghash(h, &hash, nonce)
        let lens = gcm_lengths(0, (nonce.length() as uint64) * 8)
        padded_ghash(h, &hash, lens[..])
        counter[..].copy_from(hash[..])
    }
}

//go:linkname gcm_auth crypto/internal/fips140/aes/gcm.gcmAuth
// gcm_auth calculates GHASH(additionalData, ciphertext), masks the result
// with tagMask and writes the result to out.
function gcm_auth(mutable out: [byte], h: &GcmHashKey, tag_mask: &[byte; GCM_BLOCK_SIZE], ciphertext: [byte], additional_data: [byte]) {
    let mutable hash: [byte; 16] = ([byte; 16])::zero()
    padded_ghash(h, &hash, additional_data)
    padded_ghash(h, &hash, ciphertext)
    let lens = gcm_lengths((additional_data.length() as uint64) * 8, (ciphertext.length() as uint64) * 8)
    padded_ghash(h, &hash, lens[..])
    out.copy_from(hash[..])
    for i in 0..<out.length() {
        out[i] ^= tag_mask[i]
    }
}

function seal(out: [byte], g: &GCM, nonce: [byte], plaintext: [byte], data: [byte]) {
    when {
        use_gcm => {
            seal_kma(out, g, nonce, plaintext, data)
        }
        use_ghash => {
            seal_asm(out, g, nonce, plaintext, data)
        }
        _ => {
            seal_generic(out, g, nonce, plaintext, data)
        }
    }
}

//go:linkname seal_asm crypto/internal/fips140/aes/gcm.sealAsm
function seal_asm(out: [byte], mutable g: &GCM, nonce: [byte], plaintext: [byte], additional_data: [byte]) {
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    derive_counter(&g.gcm_platform_data.hash_key, &counter, nonce)
    counter_crypt(g, tag_mask[..], tag_mask[..], &counter)
    counter_crypt(g, out, plaintext, &counter)
    let tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_auth(tag[..], &g.gcm_platform_data.hash_key, &tag_mask, out[..<plaintext.length()], additional_data)
    out[plaintext.length()..].copy_from(tag[..])
}

function open(out: [byte], g: &GCM, nonce: [byte], ciphertext: [byte], data: [byte]) -> Error {
    when {
        use_gcm => {
            return open_kma(out, g, nonce, ciphertext, data)
        }
        use_ghash => {
            return open_asm(out, g, nonce, ciphertext, data)
        }
        _ => {
            return open_generic(out, g, nonce, ciphertext, data)
        }
    }
}

//go:linkname open_asm crypto/internal/fips140/aes/gcm.openAsm
function open_asm(out: [byte], mutable g: &GCM, nonce: [byte], mutable ciphertext: [byte], additional_data: [byte]) -> Error {
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    derive_counter(&g.gcm_platform_data.hash_key, &counter, nonce)
    counter_crypt(g, tag_mask[..], tag_mask[..], &counter)
    let tag = ciphertext[ciphertext.length() - g.tag_size..]
    ciphertext = ciphertext[..<ciphertext.length() - g.tag_size]
    let expected_tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_auth(expected_tag[..], &g.gcm_platform_data.hash_key, &tag_mask, ciphertext, additional_data)
    if subtle::constant_time_compare(expected_tag[..<g.tag_size], tag) != 1 {
        return err_open
    }
    counter_crypt(g, out, ciphertext, &counter)
    return nil
}

const KMA_HS = 1 << 10

const KMA_LAAD = 1 << 9

const KMA_LPC = 1 << 8

const KMA_DECRYPT = 1 << 7

//go:linkname kma_gcm crypto/internal/fips140/aes/gcm.kmaGCM
// kma_gcm executes the encryption or decryption operation given by fn. The tag
// will be calculated and written to tag. cnt should contain the current
// counter state and will be overwritten with the updated counter state.
// TODO(mundaym): could pass in hash subkey
//go:noescape
extern function kma_gcm(fn: integer, key: [byte], dst: [byte], src: [byte], aad: [byte], tag: &[byte; 16], cnt: &[byte; GCM_BLOCK_SIZE])

//go:linkname seal_kma crypto/internal/fips140/aes/gcm.sealKMA
function seal_kma(out: [byte], mutable g: &GCM, nonce: [byte], plaintext: [byte], data: [byte]) {
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    derive_counter(&g.gcm_platform_data.hash_key, &counter, nonce)
    let fc = aes::block_function(&g.cipher) | KMA_LAAD | KMA_LPC
    let mutable tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    kma_gcm(fc, aes::block_key(&g.cipher), out[..<plaintext.length()], plaintext, data, &tag, &counter)
    out[plaintext.length()..].copy_from(tag[..])
}

//go:linkname open_kma crypto/internal/fips140/aes/gcm.openKMA
function open_kma(out: [byte], mutable g: &GCM, nonce: [byte], mutable ciphertext: [byte], data: [byte]) -> Error {
    let tag = ciphertext[ciphertext.length() - g.tag_size..]
    ciphertext = ciphertext[..<ciphertext.length() - g.tag_size]
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    derive_counter(&g.gcm_platform_data.hash_key, &counter, nonce)
    let fc = aes::block_function(&g.cipher) | KMA_LAAD | KMA_LPC | KMA_DECRYPT
    let mutable expected_tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    kma_gcm(fc, aes::block_key(&g.cipher), out[..<ciphertext.length()], ciphertext, data, &expected_tag, &counter)
    if subtle::constant_time_compare(expected_tag[..<g.tag_size], tag) != 1 {
        return err_open
    }
    return nil
}
