// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (!amd64 && !arm64 && !s390x && !ppc64 && !ppc64le) || purego

// Translated from go1.27.5 src/crypto/internal/fips140/aes/ctr_noasm.go
module aes

import unsafe as _

//go:linkname ctr_blocks1 crypto/internal/fips140/aes.ctrBlocks1
function ctr_blocks1(b: &Block, dst: &[byte; block_size], src: &[byte; block_size], ivlo: uint64, ivhi: uint64) {
    ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks2 crypto/internal/fips140/aes.ctrBlocks2
function ctr_blocks2(b: &Block, dst: &[byte; 2 * block_size], src: &[byte; 2 * block_size], ivlo: uint64, ivhi: uint64) {
    ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks4 crypto/internal/fips140/aes.ctrBlocks4
function ctr_blocks4(b: &Block, dst: &[byte; 4 * block_size], src: &[byte; 4 * block_size], ivlo: uint64, ivhi: uint64) {
    ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
}

//go:linkname ctr_blocks8 crypto/internal/fips140/aes.ctrBlocks8
function ctr_blocks8(b: &Block, dst: &[byte; 8 * block_size], src: &[byte; 8 * block_size], ivlo: uint64, ivhi: uint64) {
    ctr_blocks(b, dst[..], src[..], ivlo, ivhi)
}
