// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (!s390x && !ppc64 && !ppc64le) || purego

// X 0.0.2 — src/crypto/internal/fips140/aes/cbc_noasm.x
module aes

import unsafe as _

//x:linkname crypt_blocks_enc crypto/internal/fips140/aes.cryptBlocksEnc
function crypt_blocks_enc(b: &Block, civ: &[byte; BLOCK_SIZE], dst: [byte], src: [byte]) {
    crypt_blocks_enc_generic(b, civ, dst, src)
}

//x:linkname crypt_blocks_dec crypto/internal/fips140/aes.cryptBlocksDec
function crypt_blocks_dec(b: &Block, civ: &[byte; BLOCK_SIZE], dst: [byte], src: [byte]) {
    crypt_blocks_dec_generic(b, civ, dst, src)
}
