// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!s390x && !ppc64 && !ppc64le) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/cbc_noasm.go
module aes

import unsafe as _

//go:linkname crypt_blocks_enc crypto/internal/fips140/aes.cryptBlocksEnc
function crypt_blocks_enc(b: &Block, civ: &[byte; BLOCK_SIZE], dst: [byte], src: [byte]) {
    crypt_blocks_enc_generic(b, civ, dst, src)
}

//go:linkname crypt_blocks_dec crypto/internal/fips140/aes.cryptBlocksDec
function crypt_blocks_dec(b: &Block, civ: &[byte; BLOCK_SIZE], dst: [byte], src: [byte]) {
    crypt_blocks_dec_generic(b, civ, dst, src)
}
