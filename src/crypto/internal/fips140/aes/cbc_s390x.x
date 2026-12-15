// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !purego

// X 0.0.2 — src/crypto/internal/fips140/aes/cbc_s390x.x
module aes

import unsafe as _

//x:linkname crypt_blocks_chain crypto/internal/fips140/aes.cryptBlocksChain
// crypt_blocks_chain invokes the cipher message with chaining (KMC) instruction
// with the given function code. The length must be a multiple of BlockSize (16).
//x:noescape
extern function crypt_blocks_chain(c: Code, iv: &byte, key: &byte, dst: &byte, src: &byte, length: integer)

//x:linkname crypt_blocks_enc crypto/internal/fips140/aes.cryptBlocksEnc
function crypt_blocks_enc(mutable b: &Block, mutable civ: &[byte; BLOCK_SIZE], mutable dst: [byte], mutable src: [byte]) {
    if b.block.fallback != nil {
        crypt_blocks_enc_generic(b, civ, dst, src)
        return
    }
    crypt_blocks_chain(b.block.function, &civ[0], &b.block.key[0], &dst[0], &src[0], src.length())
}

//x:linkname crypt_blocks_dec crypto/internal/fips140/aes.cryptBlocksDec
function crypt_blocks_dec(mutable b: &Block, mutable civ: &[byte; BLOCK_SIZE], mutable dst: [byte], mutable src: [byte]) {
    if b.block.fallback != nil {
        crypt_blocks_dec_generic(b, civ, dst, src)
        return
    }
    crypt_blocks_chain(b.block.function + 128, &civ[0], &b.block.key[0], &dst[0], &src[0], src.length())
}
