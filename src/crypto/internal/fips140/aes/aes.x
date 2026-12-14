// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/aes.go
module aes

import crypto.internal.fips140
import crypto.internal.fips140.alias
import strconv
import unsafe as _

// BLOCK_SIZE is the AES block size in bytes.
export const BLOCK_SIZE = 16

// A Block is an instance of AES using a particular key.
// It is safe for concurrent use.
export struct Block {
    block: Block_inner,
}

function (self_recv: &Block).round_keys_size() -> integer {
    return self_recv.block.block_expanded.round_keys_size()
}

// BlockExpanded is the block type used for all architectures except s390x,
// which feeds the raw key directly to its instructions.
struct BlockExpanded {
    rounds: integer,
    enc: [uint32; 60],
    dec: [uint32; 60],
}

const AES128_KEY_SIZE = 16

const AES192_KEY_SIZE = 24

const AES256_KEY_SIZE = 32

const AES128_ROUNDS = 10

const AES192_ROUNDS = 12

const AES256_ROUNDS = 14

// BlockExpanded.round_keys_size returns the number of uint32 of c.end or c.dec that are used.
function (b: &BlockExpanded).round_keys_size() -> integer {
    return (b.rounds + 1) * 128 / 32
}

export type KeySizeError = integer

export function (k: KeySizeError).error() -> string {
    return "crypto/aes: invalid key size " + strconv::itoa(k as integer)
}

//go:linkname new crypto/internal/fips140/aes.New
// new creates and returns a new [cipher.Block] implementation.
// The key argument should be the AES key, either 16, 24, or 32 bytes to select
// AES-128, AES-192, or AES-256.
export function new(key: [byte]) -> (&Block, Error) {
    return new_outlined(&Block {}, key)
}

//go:linkname new_outlined crypto/internal/fips140/aes.newOutlined
// new_outlined is marked go:noinline to avoid it inlining into New, and making New
// too complex to inline itself.
//go:noinline
function new_outlined(b: &Block, key: [byte]) -> (&Block, Error) {
    when key.length() is {
        AES128_KEY_SIZE | AES192_KEY_SIZE | AES256_KEY_SIZE => {
        }
        _ => {
            return (nil, key.length() as KeySizeError)
        }
    }
    return (new_block(b, key), nil)
}

//go:linkname new_block_expanded crypto/internal/fips140/aes.newBlockExpanded
function new_block_expanded(mutable c: &BlockExpanded, key: [byte]) {
    when key.length() is {
        AES128_KEY_SIZE => {
            c.rounds = AES128_ROUNDS
        }
        AES192_KEY_SIZE => {
            c.rounds = AES192_ROUNDS
        }
        AES256_KEY_SIZE => {
            c.rounds = AES256_ROUNDS
        }
    }
    expand_key_generic(c, key)
}

export function (c: &Block).block_size() -> integer {
    return BLOCK_SIZE
}

export function (c: &Block).encrypt(dst: [byte], src: [byte]) {
    fips140::record_non_approved()
    if src.length() < BLOCK_SIZE {
        panic("crypto/aes: input not full block")
    }
    if dst.length() < BLOCK_SIZE {
        panic("crypto/aes: output not full block")
    }
    if alias::inexact_overlap(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE]) {
        panic("crypto/aes: invalid buffer overlap")
    }
    encrypt_block(c, dst, src)
}

export function (c: &Block).decrypt(dst: [byte], src: [byte]) {
    fips140::record_non_approved()
    if src.length() < BLOCK_SIZE {
        panic("crypto/aes: input not full block")
    }
    if dst.length() < BLOCK_SIZE {
        panic("crypto/aes: output not full block")
    }
    if alias::inexact_overlap(dst[..<BLOCK_SIZE], src[..<BLOCK_SIZE]) {
        panic("crypto/aes: invalid buffer overlap")
    }
    decrypt_block(c, dst, src)
}

//go:linkname encrypt_block_internal crypto/internal/fips140/aes.EncryptBlockInternal
// encrypt_block_internal applies the AES encryption function to one block.
// It is an internal function meant only for the gcm package.
export function encrypt_block_internal(c: &Block, dst: [byte], src: [byte]) {
    encrypt_block(c, dst, src)
}
