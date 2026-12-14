// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64 || ppc64 || ppc64le) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/aes_asm.go
module aes

import crypto.internal.fips140deps.cpu
import crypto.internal.fips140deps.godebug
import crypto.internal.impl
import unsafe as _

//go:linkname encrypt_block_asm crypto/internal/fips140/aes.encryptBlockAsm
//go:noescape
extern function encrypt_block_asm(nr: integer, xk: &uint32, dst: &byte, src: &byte)

//go:linkname decrypt_block_asm crypto/internal/fips140/aes.decryptBlockAsm
//go:noescape
extern function decrypt_block_asm(nr: integer, xk: &uint32, dst: &byte, src: &byte)

//go:linkname expand_key_asm crypto/internal/fips140/aes.expandKeyAsm
//go:noescape
extern function expand_key_asm(nr: integer, key: &byte, enc: &uint32, dec: &uint32)

//go:linkname supports_aes crypto/internal/fips140/aes.supportsAES
let mutable supports_aes = (cpu::x86_has_aes and cpu::x86_has_sse41 and cpu::x86_has_ssse3) or cpu::arm64_has_aes or cpu::PPC64 or cpu::PPC64LE

function init() {
    if cpu::AMD64 {
        impl::register("aes", "AES-NI", &supports_aes)
    }
    if cpu::ARM64 {
        impl::register("aes", "Armv8.0", &supports_aes)
    }
    if cpu::PPC64 or cpu::PPC64LE {
        if godebug::value("#ppc64aes") == "off" {
            supports_aes = false
        }
        impl::register("aes", "POWER8", &supports_aes)
    }
}

//go:linkname check_generic_is_expected crypto/internal/fips140/aes.checkGenericIsExpected
// check_generic_is_expected is called by the variable-time implementation to make
// sure it is not used when hardware support is available. It shouldn't happen,
// but this way it's more evidently correct.
function check_generic_is_expected() {
    if supports_aes {
        panic("crypto/aes: internal error: using generic implementation despite hardware support")
    }
}

struct Block_inner {
    block_expanded: BlockExpanded,
}

function (self_recv: &Block_inner).round_keys_size() -> integer {
    return self_recv.block_expanded.round_keys_size()
}

//go:linkname new_block crypto/internal/fips140/aes.newBlock
function new_block(mutable c: &Block, mutable key: [byte]) -> &Block {
    when key.length() is {
        AES128_KEY_SIZE => {
            c.block.block_expanded.rounds = AES128_ROUNDS
        }
        AES192_KEY_SIZE => {
            c.block.block_expanded.rounds = AES192_ROUNDS
        }
        AES256_KEY_SIZE => {
            c.block.block_expanded.rounds = AES256_ROUNDS
        }
    }
    if supports_aes {
        expand_key_asm(c.block.block_expanded.rounds, &key[0], &c.block.block_expanded.enc[0], &c.block.block_expanded.dec[0])
    } else {
        expand_key_generic(&c.block.block_expanded, key)
    }
    return c
}

//go:linkname encryption_key_schedule crypto/internal/fips140/aes.EncryptionKeySchedule
// encryption_key_schedule is used from the GCM implementation to access the
// precomputed AES key schedule, to pass to the assembly implementation.
export function encryption_key_schedule(mutable c: &Block) -> [uint32] {
    return c.block.block_expanded.enc[..<c.block.block_expanded.round_keys_size()]
}

//go:linkname encrypt_block crypto/internal/fips140/aes.encryptBlock
function encrypt_block(mutable c: &Block, mutable dst: [byte], mutable src: [byte]) {
    if supports_aes {
        encrypt_block_asm(c.block.block_expanded.rounds, &c.block.block_expanded.enc[0], &dst[0], &src[0])
    } else {
        encrypt_block_generic(&c.block.block_expanded, dst, src)
    }
}

//go:linkname decrypt_block crypto/internal/fips140/aes.decryptBlock
function decrypt_block(mutable c: &Block, mutable dst: [byte], mutable src: [byte]) {
    if supports_aes {
        decrypt_block_asm(c.block.block_expanded.rounds, &c.block.block_expanded.dec[0], &dst[0], &src[0])
    } else {
        decrypt_block_generic(&c.block.block_expanded, dst, src)
    }
}
