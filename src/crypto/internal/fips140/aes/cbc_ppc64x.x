// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (ppc64 || ppc64le) && !purego

// X 0.0.1 — src/crypto/internal/fips140/aes/cbc_ppc64x.x
module aes

import unsafe as _

//x:linkname crypt_blocks_chain crypto/internal/fips140/aes.cryptBlocksChain
// crypt_blocks_chain invokes the cipher message identifying encrypt or decrypt.
//x:noescape
extern function crypt_blocks_chain(src: &byte, dst: &byte, length: integer, key: &uint32, iv: &byte, enc: integer, nr: integer)

const CBC_ENCRYPT = 1

const CBC_DECRYPT = 0

//x:linkname crypt_blocks_enc crypto/internal/fips140/aes.cryptBlocksEnc
function crypt_blocks_enc(mutable b: &Block, mutable civ: &[byte; BLOCK_SIZE], mutable dst: [byte], mutable src: [byte]) {
    if not supports_aes {
        crypt_blocks_enc_generic(b, civ, dst, src)
    } else {
        crypt_blocks_chain(&src[0], &dst[0], src.length(), &b.block.block_expanded.enc[0], &civ[0], CBC_ENCRYPT, b.block.block_expanded.rounds)
    }
}

//x:linkname crypt_blocks_dec crypto/internal/fips140/aes.cryptBlocksDec
function crypt_blocks_dec(mutable b: &Block, mutable civ: &[byte; BLOCK_SIZE], mutable dst: [byte], mutable src: [byte]) {
    if not supports_aes {
        crypt_blocks_dec_generic(b, civ, dst, src)
    } else {
        crypt_blocks_chain(&src[0], &dst[0], src.length(), &b.block.block_expanded.dec[0], &civ[0], CBC_DECRYPT, b.block.block_expanded.rounds)
    }
}
