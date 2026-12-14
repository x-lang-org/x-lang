// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm_asm.go
module gcm

import crypto.internal.fips140.aes
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

//go:linkname gcm_aes_init crypto/internal/fips140/aes/gcm.gcmAesInit
//go:noescape
extern function gcm_aes_init(product_table: &[byte; 256], ks: [uint32])

//go:linkname gcm_aes_data crypto/internal/fips140/aes/gcm.gcmAesData
//go:noescape
extern function gcm_aes_data(product_table: &[byte; 256], data: [byte], t: &[byte; 16])

//go:linkname gcm_aes_enc crypto/internal/fips140/aes/gcm.gcmAesEnc
//go:noescape
extern function gcm_aes_enc(product_table: &[byte; 256], dst: [byte], src: [byte], ctr: &[byte; 16], t: &[byte; 16], ks: [uint32])

//go:linkname gcm_aes_dec crypto/internal/fips140/aes/gcm.gcmAesDec
//go:noescape
extern function gcm_aes_dec(product_table: &[byte; 256], dst: [byte], src: [byte], ctr: &[byte; 16], t: &[byte; 16], ks: [uint32])

//go:linkname gcm_aes_finish crypto/internal/fips140/aes/gcm.gcmAesFinish
//go:noescape
extern function gcm_aes_finish(product_table: &[byte; 256], tag_mask: &[byte; 16], t: &[byte; 16], p_len: uint64, d_len: uint64)

//go:linkname supports_aesgcm crypto/internal/fips140/aes/gcm.supportsAESGCM
// Keep in sync with crypto/tls.hasAESGCMHardwareSupport.
let mutable supports_aesgcm = (cpu::x86_has_aes and cpu::x86_has_pclmulqdq and cpu::x86_has_sse41 and cpu::x86_has_ssse3) or (cpu::arm64_has_aes and cpu::arm64_has_pmull)

function init() {
    if cpu::AMD64 {
        impl::register("gcm", "AES-NI", &supports_aesgcm)
    }
    if cpu::ARM64 {
        impl::register("gcm", "Armv8.0", &supports_aesgcm)
    }
}

//go:linkname check_generic_is_expected crypto/internal/fips140/aes/gcm.checkGenericIsExpected
// check_generic_is_expected is called by the variable-time implementation to make
// sure it is not used when hardware support is available. It shouldn't happen,
// but this way it's more evidently correct.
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
    gcm_aes_init(&g.gcm_platform_data.product_table, aes::encryption_key_schedule(&g.cipher))
}

function seal(out: [byte], mutable g: &GCM, nonce: [byte], plaintext: [byte], data: [byte]) {
    if not supports_aesgcm {
        seal_generic(out, g, nonce, plaintext, data)
        return
    }
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    if nonce.length() == GCM_STANDARD_NONCE_SIZE {
        counter[..].copy_from(nonce)
        counter[GCM_BLOCK_SIZE - 1] = 1
    } else {
        gcm_aes_data(&g.gcm_platform_data.product_table, nonce, &counter)
        gcm_aes_finish(&g.gcm_platform_data.product_table, &tag_mask, &counter, nonce.length() as uint64, 0 as uint64)
    }
    aes::encrypt_block_internal(&g.cipher, tag_mask[..], counter[..])
    let mutable tag_out: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_aes_data(&g.gcm_platform_data.product_table, data, &tag_out)
    if plaintext.length() > 0 {
        gcm_aes_enc(&g.gcm_platform_data.product_table, out, plaintext, &counter, &tag_out, aes::encryption_key_schedule(&g.cipher))
    }
    gcm_aes_finish(&g.gcm_platform_data.product_table, &tag_mask, &tag_out, plaintext.length() as uint64, data.length() as uint64)
    out[plaintext.length()..].copy_from(tag_out[..])
}

function open(out: [byte], mutable g: &GCM, nonce: [byte], mutable ciphertext: [byte], data: [byte]) -> Error {
    if not supports_aesgcm {
        return open_generic(out, g, nonce, ciphertext, data)
    }
    let tag = ciphertext[ciphertext.length() - g.tag_size..]
    ciphertext = ciphertext[..<ciphertext.length() - g.tag_size]
    let mutable counter: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    let mutable tag_mask: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    if nonce.length() == GCM_STANDARD_NONCE_SIZE {
        counter[..].copy_from(nonce)
        counter[GCM_BLOCK_SIZE - 1] = 1
    } else {
        gcm_aes_data(&g.gcm_platform_data.product_table, nonce, &counter)
        gcm_aes_finish(&g.gcm_platform_data.product_table, &tag_mask, &counter, nonce.length() as uint64, 0 as uint64)
    }
    aes::encrypt_block_internal(&g.cipher, tag_mask[..], counter[..])
    let mutable expected_tag: [byte; GCM_TAG_SIZE] = ([byte; 16])::zero()
    gcm_aes_data(&g.gcm_platform_data.product_table, data, &expected_tag)
    if ciphertext.length() > 0 {
        gcm_aes_dec(&g.gcm_platform_data.product_table, out, ciphertext, &counter, &expected_tag, aes::encryption_key_schedule(&g.cipher))
    }
    gcm_aes_finish(&g.gcm_platform_data.product_table, &tag_mask, &expected_tag, ciphertext.length() as uint64, data.length() as uint64)
    if subtle::constant_time_compare(expected_tag[..<g.tag_size], tag) != 1 {
        return err_open
    }
    return nil
}
