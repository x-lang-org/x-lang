// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// OFB (Output Feedback) Mode.

// Translated from go1.27.5 src/crypto/cipher/ofb.go
module cipher

import crypto.internal.fips140.alias
import crypto.internal.fips140only
import crypto.subtle

struct Ofb {
    b: Block,
    cipher: [byte],
    out: [byte],
    out_used: integer,
}

// new_ofb returns a `Stream` that encrypts or decrypts using the block cipher b
// in output feedback mode. The initialization vector iv's length must be equal
// to b's block size.
// Deprecated: OFB mode is not authenticated, which generally enables active
// attacks to manipulate and recover the plaintext. It is recommended that
// applications use `AEAD` modes instead. The standard library implementation of
// OFB is also unoptimized and not validated as part of the FIPS 140-3 module.
// If an unauthenticated `Stream` mode is required, use `new_ctr` instead.
export function new_ofb(b: Block, iv: [byte]) -> Stream {
    if fips140only::enforced() {
        panic("crypto/cipher: use of OFB is not allowed in FIPS 140-only mode")
    }
    let block_size = b.block_size()
    if iv.length() != block_size {
        panic("cipher.NewOFB: IV length must equal block size")
    }
    let mutable buf_size = STREAM_BUFFER_SIZE
    if buf_size < block_size {
        buf_size = block_size
    }
    let x = &Ofb { b: b, cipher: ([byte])::with_length(block_size), out: ([byte])::with_capacity(buf_size), out_used: 0 }
    x.cipher.copy_from(iv)
    return x
}

function (mutable x: &Ofb).refill() {
    let bs = x.b.block_size()
    let mutable remain = x.out.length() - x.out_used
    if remain > x.out_used {
        return
    }
    x.out.copy_from(x.out[x.out_used..])
    x.out = x.out[..<x.out.capacity()]
    while remain < x.out.length() - bs {
        x.b.encrypt(x.cipher, x.cipher)
        x.out[remain..].copy_from(x.cipher)
        remain += bs
    }
    x.out = x.out[..<remain]
    x.out_used = 0
}

export function (mutable x: &Ofb).xor_key_stream(mutable dst: [byte], mutable src: [byte]) {
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    while src.length() > 0 {
        if x.out_used >= x.out.length() - x.b.block_size() {
            x.refill()
        }
        let n = subtle::xor_bytes(dst, src, x.out[x.out_used..])
        dst = dst[n..]
        src = src[n..]
        x.out_used += n
    }
}
