// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Counter (CTR) mode.
// CTR converts a block cipher into a stream cipher by
// repeatedly encrypting an incrementing counter and
// xoring the resulting stream of data with the input.
// See NIST SP 800-38A, pp 13-15

// Translated from go1.27.5 src/crypto/cipher/ctr.go
module cipher

import bytes
import crypto.internal.fips140.aes
import crypto.internal.fips140.alias
import crypto.internal.fips140only
import crypto.subtle

struct Ctr {
    b: Block,
    ctr: [byte],
    out: [byte],
    out_used: integer,
}

const STREAM_BUFFER_SIZE = 512

// CtrAble is an interface implemented by ciphers that have a specific optimized
// implementation of CTR. crypto/aes doesn't use this anymore, and we'd like to
// eventually remove it.
interface CtrAble {
    function new_ctr(iv: [byte]) -> Stream
}

// new_ctr returns a `Stream` which encrypts/decrypts using the given `Block` in
// counter mode. The length of iv must be the same as the `Block`'s block size.
export function new_ctr(block: Block, iv: [byte]) -> Stream {
    {
        let (block, ok) = try_as<&aes::Block>(block)
        if ok {
            return AesCtrWrapper { c: aes::new_ctr(block, iv) }
        }
    }
    if fips140only::enforced() {
        panic("crypto/cipher: use of CTR with non-AES ciphers is not allowed in FIPS 140-only mode")
    }
    {
        let (ctr, ok) = try_as<CtrAble>(block)
        if ok {
            return ctr.new_ctr(iv)
        }
    }
    if iv.length() != block.block_size() {
        panic("cipher.NewCTR: IV length must equal block size")
    }
    let mutable buf_size = STREAM_BUFFER_SIZE
    if buf_size < block.block_size() {
        buf_size = block.block_size()
    }
    return &Ctr { b: block, ctr: bytes::clone(iv), out: ([byte])::with_capacity(buf_size), out_used: 0 }
}

// AesCtrWrapper hides extra methods from aes.CTR.
struct AesCtrWrapper {
    c: &aes::CTR,
}

export function (mutable x: AesCtrWrapper).xor_key_stream(dst: [byte], src: [byte]) {
    x.c.xor_key_stream(dst, src)
}

function (mutable x: &Ctr).refill() {
    let mutable remain = x.out.length() - x.out_used
    x.out.copy_from(x.out[x.out_used..])
    x.out = x.out[..<x.out.capacity()]
    let bs = x.b.block_size()
    while remain <= x.out.length() - bs {
        x.b.encrypt(x.out[remain..], x.ctr)
        remain += bs
        {
            let mutable i = x.ctr.length() - 1
            while i >= 0 {
                x.ctr[i] += 1
                if x.ctr[i] != 0 {
                    break
                }
                i -= 1
            }
        }
    }
    x.out = x.out[..<remain]
    x.out_used = 0
}

export function (mutable x: &Ctr).xor_key_stream(mutable dst: [byte], mutable src: [byte]) {
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    {
        let (_, ok) = try_as<&aes::Block>(x.b)
        if ok {
            panic("crypto/cipher: internal error: generic CTR used with AES")
        }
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
