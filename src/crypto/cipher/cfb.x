// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// CFB (Cipher Feedback) Mode.

// Translated from go1.27.5 src/crypto/cipher/cfb.go
module cipher

import crypto.internal.fips140.alias
import crypto.internal.fips140only
import crypto.subtle

struct Cfb {
    b: Block,
    next: [byte],
    out: [byte],
    out_used: integer,
    decrypt: boolean,
}

export function (mutable x: &Cfb).xor_key_stream(mutable dst: [byte], mutable src: [byte]) {
    if dst.length() < src.length() {
        panic("crypto/cipher: output smaller than input")
    }
    if alias::inexact_overlap(dst[..<src.length()], src) {
        panic("crypto/cipher: invalid buffer overlap")
    }
    while src.length() > 0 {
        if x.out_used == x.out.length() {
            x.b.encrypt(x.out, x.next)
            x.out_used = 0
        }
        if x.decrypt {
            x.next[x.out_used..].copy_from(src)
        }
        let n = subtle::xor_bytes(dst, src, x.out[x.out_used..])
        if not x.decrypt {
            x.next[x.out_used..].copy_from(dst)
        }
        dst = dst[n..]
        src = src[n..]
        x.out_used += n
    }
}

// new_cfb_encrypter returns a `Stream` which encrypts with cipher feedback mode,
// using the given `Block`. The iv must be the same length as the `Block`'s block
// size.
// Deprecated: CFB mode is not authenticated, which generally enables active
// attacks to manipulate and recover the plaintext. It is recommended that
// applications use `AEAD` modes instead. The standard library implementation of
// CFB is also unoptimized and not validated as part of the FIPS 140-3 module.
// If an unauthenticated `Stream` mode is required, use `new_ctr` instead.
export function new_cfb_encrypter(block: Block, iv: [byte]) -> Stream {
    if fips140only::enforced() {
        panic("crypto/cipher: use of CFB is not allowed in FIPS 140-only mode")
    }
    return new_cfb(block, iv, false)
}

// new_cfb_decrypter returns a `Stream` which decrypts with cipher feedback mode,
// using the given `Block`. The iv must be the same length as the `Block`'s block
// size.
// Deprecated: CFB mode is not authenticated, which generally enables active
// attacks to manipulate and recover the plaintext. It is recommended that
// applications use `AEAD` modes instead. The standard library implementation of
// CFB is also unoptimized and not validated as part of the FIPS 140-3 module.
// If an unauthenticated `Stream` mode is required, use `new_ctr` instead.
export function new_cfb_decrypter(block: Block, iv: [byte]) -> Stream {
    if fips140only::enforced() {
        panic("crypto/cipher: use of CFB is not allowed in FIPS 140-only mode")
    }
    return new_cfb(block, iv, true)
}

function new_cfb(block: Block, iv: [byte], decrypt: boolean) -> Stream {
    let block_size = block.block_size()
    if iv.length() != block_size {
        panic("cipher.newCFB: IV length must equal block size")
    }
    let x = &Cfb {
        b: block,
        out: ([byte])::with_length(block_size),
        next: ([byte])::with_length(block_size),
        out_used: block_size,
        decrypt: decrypt,
    }
    x.next.copy_from(iv)
    return x
}
