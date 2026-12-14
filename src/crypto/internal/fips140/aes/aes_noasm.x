// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !s390x && !ppc64 && !ppc64le && !arm64) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/aes_noasm.go
module aes

import unsafe as _

struct Block {
    block_expanded: BlockExpanded,
}

//go:linkname new_block crypto/internal/fips140/aes.newBlock
function new_block(mutable c: &Block, key: [byte]) -> &Block {
    new_block_expanded(&c.block_expanded, key)
    return c
}

//go:linkname encrypt_block crypto/internal/fips140/aes.encryptBlock
function encrypt_block(mutable c: &Block, dst: [byte], src: [byte]) {
    encrypt_block_generic(&c.block_expanded, dst, src)
}

//go:linkname decrypt_block crypto/internal/fips140/aes.decryptBlock
function decrypt_block(mutable c: &Block, dst: [byte], src: [byte]) {
    decrypt_block_generic(&c.block_expanded, dst, src)
}

//go:linkname check_generic_is_expected crypto/internal/fips140/aes.checkGenericIsExpected
function check_generic_is_expected() {
}
