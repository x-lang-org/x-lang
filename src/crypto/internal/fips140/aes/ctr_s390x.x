// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/ctr_s390x.go
module aes

import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import unsafe as _

//go:linkname ctr_blocks1 crypto/internal/fips140/aes.ctrBlocks1
function ctr_blocks1(b: &Block, dst: &[byte; BLOCK_SIZE], src: &[byte; BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    ctr_blocks_s390x(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks2 crypto/internal/fips140/aes.ctrBlocks2
function ctr_blocks2(b: &Block, dst: &[byte; 2 * BLOCK_SIZE], src: &[byte; 2 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    ctr_blocks_s390x(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks4 crypto/internal/fips140/aes.ctrBlocks4
function ctr_blocks4(b: &Block, dst: &[byte; 4 * BLOCK_SIZE], src: &[byte; 4 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    ctr_blocks_s390x(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks8 crypto/internal/fips140/aes.ctrBlocks8
function ctr_blocks8(b: &Block, dst: &[byte; 8 * BLOCK_SIZE], src: &[byte; 8 * BLOCK_SIZE], ivlo: uint64, ivhi: uint64) {
    ctr_blocks_s390x(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks_s390x crypto/internal/fips140/aes.ctrBlocksS390x
function ctr_blocks_s390x(mutable b: &Block, dst: [byte], src: [byte], mutable ivlo: uint64, mutable ivhi: uint64) {
    if b.block.fallback != nil {
        ctr_blocks(b, dst, src, ivlo, ivhi)
        return
    }
    let mutable buf = ([byte])::with_length_and_capacity(src.length(), 8 * BLOCK_SIZE)
    {
        let mutable i = 0
        while i < buf.length() {
            byteorder::be_put_uint64(buf[i..], ivhi)
            byteorder::be_put_uint64(buf[i + 8..], ivlo)
            (ivlo, ivhi) = add128(ivlo, ivhi, 1)
            i += BLOCK_SIZE
        }
    }
    crypt_blocks(b.block.function, &b.block.key[0], &buf[0], &buf[0], buf.length())
    subtle::xor_bytes(buf, src, buf)
    dst.copy_from(buf)
}
