// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/ctr.go
module aes

import crypto.internal.fips140
import crypto.internal.fips140.alias
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import math.bits
import unsafe as _

export struct CTR {
    b: Block,
    ivlo: uint64,
    ivhi: uint64,
    offset: uint64,
}

//go:linkname new_ctr crypto/internal/fips140/aes.NewCTR
export function new_ctr(b: &Block, iv: [byte]) -> &CTR {
    let mutable c = new_ctr_inner(b, iv)
    return &c
}

//go:linkname new_ctr_inner crypto/internal/fips140/aes.newCTR
function new_ctr_inner(b: &Block, iv: [byte]) -> CTR {
    if iv.length() != BLOCK_SIZE {
        panic("bad IV length")
    }
    return CTR { b: *b, ivlo: byteorder::be_uint64(iv[8..<16]), ivhi: byteorder::be_uint64(iv[0..<8]), offset: 0 }
}

export function (mutable c: &CTR).xor_key_stream(dst: [byte], src: [byte]) {
    c.xor_key_stream_at(dst, src, c.offset)
    let mutable carry: uint64 = 0
    (c.offset, carry) = bits::add64(c.offset, src.length() as uint64, 0)
    if carry != 0 {
        panic("crypto/aes: counter overflow")
    }
}

//go:linkname round_to_block crypto/internal/fips140/aes.RoundToBlock
// round_to_block is used by CTR_DRBG, which discards the rightmost unused bits at
// each request. It rounds the offset up to the next block boundary.
export function round_to_block(mutable c: &CTR) {
    {
        let remainder = c.offset % BLOCK_SIZE
        if remainder != 0 {
            let mutable carry: uint64 = 0
            (c.offset, carry) = bits::add64(c.offset, BLOCK_SIZE - remainder, 0)
            if carry != 0 {
                panic("crypto/aes: counter overflow")
            }
        }
    }
}

// CTR.xor_key_stream_at behaves like XORKeyStream but keeps no state, and instead
// seeks into the keystream by the given bytes offset from the start (ignoring
// any XORKetStream calls). This allows for random access into the keystream, up
// to 16 EiB from the start.
export function (mutable c: &CTR).xor_key_stream_at(mutable dst: [byte], mutable src: [byte], offset: uint64) {
    if dst.length() < src.length() {
        panic("crypto/aes: len(dst) < len(src)")
    }
    dst = dst[..<src.length()]
    if alias::inexact_overlap(dst, src) {
        panic("crypto/aes: invalid buffer overlap")
    }
    fips140::record_approved()
    let (mutable ivlo, mutable ivhi) = add128(c.ivlo, c.ivhi, offset / BLOCK_SIZE)
    {
        let block_offset = offset % BLOCK_SIZE
        if block_offset != 0 {
            let mutable in: [byte; BLOCK_SIZE] = ([byte; 16])::zero()
            let mutable out: [byte; BLOCK_SIZE] = ([byte; 16])::zero()
            in[block_offset..].copy_from(src)
            ctr_blocks1(&c.b, &out, &in, ivlo, ivhi)
            let n = dst.copy_from(out[block_offset..])
            src = src[n..]
            dst = dst[n..]
            (ivlo, ivhi) = add128(ivlo, ivhi, 1)
        }
    }
    while src.length() >= 8 * BLOCK_SIZE {
        ctr_blocks8(&c.b, dst as &[byte; 8 * BLOCK_SIZE], src as &[byte; 8 * BLOCK_SIZE], ivlo, ivhi)
        src = src[8 * BLOCK_SIZE..]
        dst = dst[8 * BLOCK_SIZE..]
        (ivlo, ivhi) = add128(ivlo, ivhi, 8)
    }
    if src.length() >= 4 * BLOCK_SIZE {
        ctr_blocks4(&c.b, dst as &[byte; 4 * BLOCK_SIZE], src as &[byte; 4 * BLOCK_SIZE], ivlo, ivhi)
        src = src[4 * BLOCK_SIZE..]
        dst = dst[4 * BLOCK_SIZE..]
        (ivlo, ivhi) = add128(ivlo, ivhi, 4)
    }
    if src.length() >= 2 * BLOCK_SIZE {
        ctr_blocks2(&c.b, dst as &[byte; 2 * BLOCK_SIZE], src as &[byte; 2 * BLOCK_SIZE], ivlo, ivhi)
        src = src[2 * BLOCK_SIZE..]
        dst = dst[2 * BLOCK_SIZE..]
        (ivlo, ivhi) = add128(ivlo, ivhi, 2)
    }
    if src.length() >= 1 * BLOCK_SIZE {
        ctr_blocks1(&c.b, dst as &[byte; 1 * BLOCK_SIZE], src as &[byte; 1 * BLOCK_SIZE], ivlo, ivhi)
        src = src[1 * BLOCK_SIZE..]
        dst = dst[1 * BLOCK_SIZE..]
        (ivlo, ivhi) = add128(ivlo, ivhi, 1)
    }
    if src.length() != 0 {
        let mutable in: [byte; BLOCK_SIZE] = ([byte; 16])::zero()
        let mutable out: [byte; BLOCK_SIZE] = ([byte; 16])::zero()
        in[..].copy_from(src)
        ctr_blocks1(&c.b, &out, &in, ivlo, ivhi)
        dst.copy_from(out[..])
    }
}

//go:linkname ctr_blocks crypto/internal/fips140/aes.ctrBlocks
function ctr_blocks(b: &Block, dst: [byte], src: [byte], mutable ivlo: uint64, mutable ivhi: uint64) {
    let buf = ([byte])::with_length_and_capacity(src.length(), 8 * BLOCK_SIZE)
    {
        let mutable i = 0
        while i < buf.length() {
            byteorder::be_put_uint64(buf[i..], ivhi)
            byteorder::be_put_uint64(buf[i + 8..], ivlo)
            (ivlo, ivhi) = add128(ivlo, ivhi, 1)
            encrypt_block(b, buf[i..], buf[i..])
            i += BLOCK_SIZE
        }
    }
    subtle::xor_bytes(buf, src, buf)
    dst.copy_from(buf)
}

function add128(mutable lo: uint64, mutable hi: uint64, x: uint64) -> (uint64, uint64) {
    let mutable c: uint64 = 0
    (lo, c) = bits::add64(lo, x, 0)
    (hi, _) = bits::add64(hi, 0, c)
    return (lo, hi)
}
