// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/gcm.go
module gcm

import crypto.internal.fips140
import crypto.internal.fips140.aes
import crypto.internal.fips140.alias
import errors
import unsafe as _

// GCM represents a Galois Counter Mode with a specific key.
export struct GCM {
    cipher: aes::Block,
    nonce_size_field: integer,
    tag_size: integer,
    gcm_platform_data: GcmPlatformData,
}

//go:linkname new crypto/internal/fips140/aes/gcm.New
export function new(cipher: &aes::Block, nonce_size: integer, tag_size: integer) -> (&GCM, Error) {
    return new_gcm(&GCM {}, cipher, nonce_size, tag_size)
}

//go:linkname new_gcm crypto/internal/fips140/aes/gcm.newGCM
// new_gcm is marked go:noinline to avoid it inlining into New, and making New
// too complex to inline itself.
//go:noinline
function new_gcm(mutable g: &GCM, mutable cipher: &aes::Block, nonce_size: integer, tag_size: integer) -> (&GCM, Error) {
    if tag_size < GCM_MINIMUM_TAG_SIZE or tag_size > GCM_BLOCK_SIZE {
        return (nil, errors::new("cipher: incorrect tag size given to GCM"))
    }
    if nonce_size <= 0 {
        return (nil, errors::new("cipher: the nonce can't have zero length"))
    }
    if cipher.block_size() != GCM_BLOCK_SIZE {
        return (nil, errors::new("cipher: NewGCM requires 128-bit block cipher"))
    }
    g.cipher = *cipher
    g.nonce_size_field = nonce_size
    g.tag_size = tag_size
    init_gcm(g)
    return (g, nil)
}

const GCM_BLOCK_SIZE = 16

const GCM_TAG_SIZE = 16

const GCM_MINIMUM_TAG_SIZE = 12

const GCM_STANDARD_NONCE_SIZE = 12

export function (g: &GCM).nonce_size() -> integer {
    return g.nonce_size_field
}

export function (g: &GCM).overhead() -> integer {
    return g.tag_size
}

export function (mutable g: &GCM).seal(dst: [byte], nonce: [byte], plaintext: [byte], data: [byte]) -> [byte] {
    fips140::record_non_approved()
    return g.seal_after_indicator(dst, nonce, plaintext, data)
}

function (g: &GCM).seal_after_indicator(dst: [byte], nonce: [byte], plaintext: [byte], data: [byte]) -> [byte] {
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
    if alias::any_overlap(out, data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    seal(out, g, nonce, plaintext, data)
    return ret
}

//go:linkname err_open crypto/internal/fips140/aes/gcm.errOpen
let err_open = errors::new("cipher: message authentication failed")

export function (g: &GCM).open(dst: [byte], nonce: [byte], ciphertext: [byte], data: [byte]) -> ([byte], Error) {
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
    if alias::any_overlap(out, data) {
        panic("crypto/cipher: invalid buffer overlap of output and additional data")
    }
    fips140::record_approved()
    {
        let err = open(out, g, nonce, ciphertext, data)
        if err != nil {
            out.clear()
            return (nil, err)
        }
    }
    return (ret, nil)
}

//go:linkname slice_for_append crypto/internal/fips140/aes/gcm.sliceForAppend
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
