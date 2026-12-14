// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm_nonces.go
module gcm

import crypto.internal.fips140
import crypto.internal.fips140.aes
import crypto.internal.fips140.alias
import crypto.internal.fips140.drbg
import crypto.internal.fips140deps.byteorder
import errors
import math
import unsafe as _

//go:linkname seal_with_random_nonce crypto/internal/fips140/aes/gcm.SealWithRandomNonce
// seal_with_random_nonce encrypts plaintext to out, and writes a random nonce to
// nonce. nonce must be 12 bytes, and out must be 16 bytes longer than plaintext.
// out and plaintext may overlap exactly or not at all. additionalData and out
// must not overlap.
// This complies with FIPS 140-3 IG C.H Scenario 2.
// Note that this is NOT a [cipher.AEAD].Seal method.
export function seal_with_random_nonce(g: &GCM, nonce: [byte], out: [byte], plaintext: [byte], additional_data: [byte]) {
    if plaintext.length() as uint64 > (((1 << 32) - 2) as uint64) * GCM_BLOCK_SIZE {
        panic("crypto/cipher: message too large for GCM")
    }
    if nonce.length() != GCM_STANDARD_NONCE_SIZE {
        panic("crypto/cipher: incorrect nonce length given to GCMWithRandomNonce")
    }
    if out.length() != plaintext.length() + GCM_TAG_SIZE {
        panic("crypto/cipher: incorrect output length given to GCMWithRandomNonce")
    }
    if alias::inexact_overlap(out, plaintext) {
        panic("crypto/cipher: invalid buffer overlap of output and input")
    }
    if alias::any_overlap(out, additional_data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    fips140::record_approved()
    drbg::read(nonce)
    seal(out, g, nonce, plaintext, additional_data)
}

//go:linkname new_gcm_with_counter_nonce crypto/internal/fips140/aes/gcm.NewGCMWithCounterNonce
// new_gcm_with_counter_nonce returns a new AEAD that works like GCM, but enforces
// the construction of deterministic nonces. The nonce must be 96 bits, the
// first 32 bits must be an encoding of the module name, and the last 64 bits
// must be a counter. The starting value of the counter is set on the first call
// to Seal, and each subsequent call must increment it as a big-endian uint64.
// If the counter reaches the starting value minus one, Seal will panic.
// This complies with FIPS 140-3 IG C.H Scenario 3.
export function new_gcm_with_counter_nonce(cipher: &aes::Block) -> (&GCMWithCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (&GCMWithCounterNonce { g: *g }, nil)
}

//go:linkname new_gcm_for_tls12 crypto/internal/fips140/aes/gcm.NewGCMForTLS12
// new_gcm_for_tls12 returns a new AEAD that works like GCM, but enforces the
// construction of nonces as specified in RFC 5288, Section 3 and RFC 9325,
// Section 7.2.1.
// This complies with FIPS 140-3 IG C.H Scenario 1.a.
export function new_gcm_for_tls12(cipher: &aes::Block) -> (&GCMWithCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (&GCMWithCounterNonce { g: *g, start_ready: true }, nil)
}

//go:linkname new_gcm_for_ssh crypto/internal/fips140/aes/gcm.NewGCMForSSH
// new_gcm_for_ssh returns a new AEAD that works like GCM, but enforces the
// construction of nonces as specified in RFC 5647.
// This complies with FIPS 140-3 IG C.H Scenario 1.d.
export function new_gcm_for_ssh(cipher: &aes::Block) -> (&GCMWithCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (&GCMWithCounterNonce { g: *g }, nil)
}

export struct GCMWithCounterNonce {
    g: GCM,
    prefix_ready: boolean,
    prefix: uint32,
    start_ready: boolean,
    start: uint64,
    next: uint64,
}

export function (g: &GCMWithCounterNonce).nonce_size() -> integer {
    return GCM_STANDARD_NONCE_SIZE
}

export function (g: &GCMWithCounterNonce).overhead() -> integer {
    return GCM_TAG_SIZE
}

// GCMWithCounterNonce.seal implements the [cipher.AEAD] interface, checking that the nonce prefix
// is stable and that the counter is strictly increasing.
// It is not safe for concurrent use.
export function (mutable g: &GCMWithCounterNonce).seal(dst: [byte], nonce: [byte], plaintext: [byte], data: [byte]) -> [byte] {
    if nonce.length() != GCM_STANDARD_NONCE_SIZE {
        panic("crypto/cipher: incorrect nonce length given to GCM")
    }
    if fips140::enabled {
        if not g.prefix_ready {
            g.prefix_ready = true
            g.prefix = byteorder::be_uint32(nonce[..<4])
        }
        if g.prefix != byteorder::be_uint32(nonce[..<4]) {
            panic("crypto/cipher: GCM nonce prefix changed")
        }
        let mutable counter = byteorder::be_uint64(nonce[nonce.length() - 8..])
        if not g.start_ready {
            g.start_ready = true
            g.start = counter
        }
        counter -= g.start
        if counter == math::MAX_UINT64 {
            panic("crypto/cipher: counter exhausted")
        }
        if counter < g.next {
            panic("crypto/cipher: counter decreased or remained the same")
        }
        g.next = counter + 1
    }
    fips140::record_approved()
    return g.g.seal_after_indicator(dst, nonce, plaintext, data)
}

export function (mutable g: &GCMWithCounterNonce).open(dst: [byte], nonce: [byte], ciphertext: [byte], data: [byte]) -> ([byte], Error) {
    fips140::record_approved()
    return g.g.open(dst, nonce, ciphertext, data)
}

//go:linkname new_gcm_with_xor_counter_nonce crypto/internal/fips140/aes/gcm.NewGCMWithXORCounterNonce
// new_gcm_with_xor_counter_nonce returns a new AEAD that works like GCM, but
// enforces the construction of deterministic nonces. The nonce must be 96 bits,
// the first 32 bits must be an encoding of the module name, and the last 64
// bits must be a counter XOR'd with a fixed value. The module name and XOR mask
// can be set with `GCMWithCounterNonce.set_nonce_prefix_and_mask`, or they are set
// on the first call to Seal, assuming the counter starts at zero. Each
// subsequent call must increment the counter as a big-endian uint64. If the
// counter reaches 2⁶⁴ minus one, Seal will panic.
// This complies with FIPS 140-3 IG C.H Scenario 3.
export function new_gcm_with_xor_counter_nonce(cipher: &aes::Block) -> (&GCMWithXORCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (&GCMWithXORCounterNonce { g: *g }, nil)
}

//go:linkname new_gcm_for_tls13 crypto/internal/fips140/aes/gcm.NewGCMForTLS13
// new_gcm_for_tls13 returns a new AEAD that works like GCM, but enforces the
// construction of nonces as specified in RFC 8446, Section 5.3.
// This complies with FIPS 140-3 IG C.H Scenario 1.a.
export function new_gcm_for_tls13(cipher: &aes::Block) -> (&GCMWithXORCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (&GCMWithXORCounterNonce { g: *g }, nil)
}

//go:linkname new_gcm_for_hpke crypto/internal/fips140/aes/gcm.NewGCMForHPKE
// new_gcm_for_hpke returns a new AEAD that works like GCM, but enforces the
// construction of nonces as specified in RFC 9180, Section 5.2.
// This complies with FIPS 140-3 IG C.H Scenario 5.
export function new_gcm_for_hpke(cipher: &aes::Block) -> (&GCMWithXORCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    return (&GCMWithXORCounterNonce { g: *g }, nil)
}

//go:linkname new_gcm_for_quic crypto/internal/fips140/aes/gcm.NewGCMForQUIC
// new_gcm_for_quic returns a new AEAD that works like GCM, but enforces the
// construction of nonces as specified in RFC 9001, Section 5.3.
// Unlike in TLS 1.3, the QUIC nonce counter does not always start at zero, as
// the packet number does not reset on key updates, so the XOR mask must be
// provided explicitly instead of being learned on the first Seal call. Note
// that the nonce passed to Seal must already be XOR'd with the IV, the IV is
// provided here only to allow Seal to enforce that the counter is strictly
// increasing.
// This complies with FIPS 140-3 IG C.H Scenario 5.
export function new_gcm_for_quic(cipher: &aes::Block, iv: [byte]) -> (&GCMWithXORCounterNonce, Error) {
    let (g, err) = new_gcm(&GCM {}, cipher, GCM_STANDARD_NONCE_SIZE, GCM_TAG_SIZE)
    if err != nil {
        return (nil, err)
    }
    let mutable gcm = &GCMWithXORCounterNonce { g: *g }
    {
        let err = gcm.set_nonce_prefix_and_mask(iv)
        if err != nil {
            return (nil, err)
        }
    }
    return (gcm, nil)
}

export struct GCMWithXORCounterNonce {
    g: GCM,
    ready: boolean,
    prefix: uint32,
    mask: uint64,
    next: uint64,
}

// GCMWithXORCounterNonce.set_nonce_prefix_and_mask sets the fixed prefix and XOR mask for the nonces used
// in Seal. It must be called before the first call to Seal.
// The first 32 bits of nonce are used as the fixed prefix, and the last 64 bits
// are used as the XOR mask.
// Note that Seal expects the nonce to be already XOR'd with the mask. The mask
// is provided here only to allow Seal to enforce that the counter is strictly
// increasing.
export function (mutable g: &GCMWithXORCounterNonce).set_nonce_prefix_and_mask(nonce: [byte]) -> Error {
    if nonce.length() != GCM_STANDARD_NONCE_SIZE {
        return errors::new("crypto/cipher: incorrect nonce length given to SetNoncePrefixAndMask")
    }
    if g.ready {
        return errors::new("crypto/cipher: SetNoncePrefixAndMask called twice or after first Seal")
    }
    g.prefix = byteorder::be_uint32(nonce[..<4])
    g.mask = byteorder::be_uint64(nonce[4..])
    g.ready = true
    return nil
}

export function (g: &GCMWithXORCounterNonce).nonce_size() -> integer {
    return GCM_STANDARD_NONCE_SIZE
}

export function (g: &GCMWithXORCounterNonce).overhead() -> integer {
    return GCM_TAG_SIZE
}

// GCMWithXORCounterNonce.seal implements the [cipher.AEAD] interface, checking that the nonce prefix
// is stable and that the counter is strictly increasing.
// It is not safe for concurrent use.
export function (mutable g: &GCMWithXORCounterNonce).seal(dst: [byte], nonce: [byte], plaintext: [byte], data: [byte]) -> [byte] {
    if nonce.length() != GCM_STANDARD_NONCE_SIZE {
        panic("crypto/cipher: incorrect nonce length given to GCM")
    }
    if fips140::enabled {
        let mutable counter = byteorder::be_uint64(nonce[nonce.length() - 8..])
        if not g.ready {
            g.ready = true
            g.mask = counter
            g.prefix = byteorder::be_uint32(nonce[..<4])
        }
        if g.prefix != byteorder::be_uint32(nonce[..<4]) {
            panic("crypto/cipher: GCM nonce prefix changed")
        }
        counter ^= g.mask
        if counter == math::MAX_UINT64 {
            panic("crypto/cipher: counter exhausted")
        }
        if counter < g.next {
            panic("crypto/cipher: counter decreased or remained the same")
        }
        g.next = counter + 1
    }
    fips140::record_approved()
    return g.g.seal_after_indicator(dst, nonce, plaintext, data)
}

export function (mutable g: &GCMWithXORCounterNonce).open(dst: [byte], nonce: [byte], ciphertext: [byte], data: [byte]) -> ([byte], Error) {
    fips140::record_approved()
    return g.g.open(dst, nonce, ciphertext, data)
}
