// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (!amd64 && !s390x && !ppc64 && !ppc64le && !arm64) || purego

// X 0.0.1 — src/crypto/internal/fips140/aes/aes_noasm.x
module aes

import unsafe as _

struct Block {
    block_expanded: BlockExpanded,
}

//x:linkname new_block crypto/internal/fips140/aes.newBlock
function new_block(mutable c: &Block, key: [byte]) -> &Block {
    new_block_expanded(&c.block_expanded, key)
    return c
}

//x:linkname encrypt_block crypto/internal/fips140/aes.encryptBlock
function encrypt_block(mutable c: &Block, dst: [byte], src: [byte]) {
    encrypt_block_generic(&c.block_expanded, dst, src)
}

//x:linkname decrypt_block crypto/internal/fips140/aes.decryptBlock
function decrypt_block(mutable c: &Block, dst: [byte], src: [byte]) {
    decrypt_block_generic(&c.block_expanded, dst, src)
}

//x:linkname check_generic_is_expected crypto/internal/fips140/aes.checkGenericIsExpected
function check_generic_is_expected() {
}
