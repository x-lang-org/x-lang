// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/aes_s390x.go
module aes

import crypto.internal.fips140deps.cpu
import crypto.internal.impl
import unsafe as _

type Code = integer

const AES128: Code = 18

const AES192: Code = 19

const AES256: Code = 20

struct Block_inner {
    function: Code,
    key: [byte],
    storage: [byte; 32],
    fallback: &BlockExpanded,
}

//go:linkname crypt_blocks crypto/internal/fips140/aes.cryptBlocks
// crypt_blocks invokes the cipher message (KM) instruction with
// the given function code. This is equivalent to AES in ECB
// mode. The length must be a multiple of BlockSize (16).
//go:noescape
extern function crypt_blocks(c: Code, key: &byte, dst: &byte, src: &byte, length: integer)

//go:linkname supports_aes crypto/internal/fips140/aes.supportsAES
let mutable supports_aes = cpu::s390_x_has_aes and cpu::s390_x_has_aescbc

function init() {
    impl::register("aes", "CPACF", &supports_aes)
}

//go:linkname check_generic_is_expected crypto/internal/fips140/aes.checkGenericIsExpected
function check_generic_is_expected() {
    if supports_aes {
        panic("crypto/aes: internal error: using generic implementation despite hardware support")
    }
}

//go:linkname new_block crypto/internal/fips140/aes.newBlock
function new_block(mutable c: &Block, key: [byte]) -> &Block {
    if not supports_aes {
        c.block.fallback = &BlockExpanded {}
        new_block_expanded(c.block.fallback, key)
        return c
    }
    when key.length() is {
        AES128_KEY_SIZE => {
            c.block.function = AES128
        }
        AES192_KEY_SIZE => {
            c.block.function = AES192
        }
        AES256_KEY_SIZE => {
            c.block.function = AES256
        }
    }
    c.block.key = c.block.storage[..<key.length()]
    c.block.key.copy_from(key)
    return c
}

//go:linkname block_function crypto/internal/fips140/aes.BlockFunction
// block_function returns the function code for the block cipher.
// It is used by the GCM implementation to invoke the KMA instruction.
export function block_function(c: &Block) -> integer {
    return c.block.function as integer
}

//go:linkname block_key crypto/internal/fips140/aes.BlockKey
// block_key returns the key for the block cipher.
// It is used by the GCM implementation to invoke the KMA instruction.
export function block_key(c: &Block) -> [byte] {
    return c.block.key
}

//go:linkname encrypt_block crypto/internal/fips140/aes.encryptBlock
function encrypt_block(mutable c: &Block, mutable dst: [byte], mutable src: [byte]) {
    if c.block.fallback != nil {
        encrypt_block_generic(c.block.fallback, dst, src)
    } else {
        crypt_blocks(c.block.function, &c.block.key[0], &dst[0], &src[0], BLOCK_SIZE)
    }
}

//go:linkname decrypt_block crypto/internal/fips140/aes.decryptBlock
function decrypt_block(mutable c: &Block, mutable dst: [byte], mutable src: [byte]) {
    if c.block.fallback != nil {
        decrypt_block_generic(c.block.fallback, dst, src)
    } else {
        crypt_blocks(c.block.function + 128, &c.block.key[0], &dst[0], &src[0], BLOCK_SIZE)
    }
}
