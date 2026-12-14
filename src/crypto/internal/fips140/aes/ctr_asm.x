// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64 || ppc64 || ppc64le) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/ctr_asm.go
module aes

import unsafe as _

//go:linkname ctr_blocks1_asm crypto/internal/fips140/aes.ctrBlocks1Asm
//go:noescape
extern function ctr_blocks1_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; BLOCK_SIZE], src: &[byte; BLOCK_SIZE], ivlo: uint64, ivhi: uint64)

//go:linkname ctr_blocks2_asm crypto/internal/fips140/aes.ctrBlocks2Asm
//go:noescape
extern function ctr_blocks2_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 2 * BLOCK_SIZE], src: &[byte; 2 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64)

//go:linkname ctr_blocks4_asm crypto/internal/fips140/aes.ctrBlocks4Asm
//go:noescape
extern function ctr_blocks4_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 4 * BLOCK_SIZE], src: &[byte; 4 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64)

//go:linkname ctr_blocks8_asm crypto/internal/fips140/aes.ctrBlocks8Asm
//go:noescape
extern function ctr_blocks8_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 8 * BLOCK_SIZE], src: &[byte; 8 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64)

//go:linkname ctr_blocks1 crypto/internal/fips140/aes.ctrBlocks1
function ctr_blocks1(mutable b: &Block, dst: &[byte; BLOCK_SIZE], src: &[byte; BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks1_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}

//go:linkname ctr_blocks2 crypto/internal/fips140/aes.ctrBlocks2
function ctr_blocks2(mutable b: &Block, dst: &[byte; 2 * BLOCK_SIZE], src: &[byte; 2 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks2_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}

//go:linkname ctr_blocks4 crypto/internal/fips140/aes.ctrBlocks4
function ctr_blocks4(mutable b: &Block, dst: &[byte; 4 * BLOCK_SIZE], src: &[byte; 4 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks4_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}

//go:linkname ctr_blocks8 crypto/internal/fips140/aes.ctrBlocks8
function ctr_blocks8(mutable b: &Block, dst: &[byte; 8 * BLOCK_SIZE], src: &[byte; 8 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks8_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}
