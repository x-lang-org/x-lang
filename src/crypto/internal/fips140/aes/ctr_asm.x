// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (amd64 || arm64 || ppc64 || ppc64le) && !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/ctr_asm.go
module aes

//go:noescape
extern function ctr_blocks1_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 16], src: &[byte; 16], ivlo: uint64, ivhi: uint64)

//go:noescape
extern function ctr_blocks2_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 32], src: &[byte; 32], ivlo: uint64, ivhi: uint64)

//go:noescape
extern function ctr_blocks4_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 64], src: &[byte; 64], ivlo: uint64, ivhi: uint64)

//go:noescape
extern function ctr_blocks8_asm(nr: integer, xk: &[uint32; 60], dst: &[byte; 128], src: &[byte; 128], ivlo: uint64, ivhi: uint64)

function ctr_blocks1(mutable b: &Block, dst: &[byte; 16], src: &[byte; 16], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks1_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}

function ctr_blocks2(mutable b: &Block, dst: &[byte; 32], src: &[byte; 32], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks2_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}

function ctr_blocks4(mutable b: &Block, dst: &[byte; 64], src: &[byte; 64], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks4_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}

function ctr_blocks8(mutable b: &Block, dst: &[byte; 128], src: &[byte; 128], ivlo: uint64, ivhi: uint64) {
    if not supports_aes {
        ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
    } else {
        ctr_blocks8_asm(b.block.block_expanded.rounds, &b.block.block_expanded.enc, dst, src, ivlo, ivhi)
    }
}
