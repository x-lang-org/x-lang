// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/ghash.go
module gcm

import crypto.internal.fips140
import crypto.internal.fips140deps.byteorder
import unsafe as _

//go:linkname ghash crypto/internal/fips140/aes/gcm.GHASH
// ghash is exposed to allow crypto/cipher to implement non-AES GCM modes.
// It is not allowed as a stand-alone operation in FIPS mode because it
// is not ACVP tested.
export function ghash(key: &[byte; 16], inputs: [[byte]]...) -> [byte] {
    fips140::record_non_approved()
    let mutable out: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
    ghash_inner(&out, key, inputs...)
    return out[..]
}

//go:linkname ghash_mul crypto/internal/fips140/aes/gcm.ghashMul
// ghash_mul does constant-time carry-less multiplication of two 32-bit integers,
// returning the 64-bit product.
function ghash_mul(x: uint32, y: uint32) -> uint64 {
    let mutable xm: [uint32; 4] = ([uint32; 4])::zero()
    let mutable ym: [uint32; 4] = ([uint32; 4])::zero()
    let mutable z: [uint64; 4] = ([uint64; 4])::zero()
    for i in 0..<4 {
        xm[i] = x & (0x11111111 << i)
        ym[i] = y & (0x11111111 << i)
    }
    for i in 0..<4 {
        z[i] = ((xm[0] as uint64) * (ym[i] as uint64)) ^ ((xm[1] as uint64) * (ym[(i + 3) % 4] as uint64)) ^ ((xm[2] as uint64) * (ym[(i + 2) % 4] as uint64)) ^ ((xm[3] as uint64) * (ym[(i + 1) % 4] as uint64))
        z[i] &= 0x1111111111111111 << i
    }
    return z[0] | z[1] | z[2] | z[3]
}

//go:linkname ghash_inner crypto/internal/fips140/aes/gcm.ghash
function ghash_inner(out: &[byte; GCM_BLOCK_SIZE], h_1: &[byte; GCM_BLOCK_SIZE], inputs: [[byte]]...) {
    out[..].clear()
    let mutable y: [uint32; 4] = ([uint32; 4])::zero()
    let mutable h: [uint32; 4] = ([uint32; 4])::zero()
    for i in 0..<4 {
        h[3 - i] = byteorder::be_uint32(h_1[i * 4..<i * 4 + 4])
    }
    let block_iterator = function(yield: ([byte]) -> boolean) {
        for input in inputs {
            while input.length() >= 16 {
                if not yield(input[..<16]) {
                    return
                }
                input = input[16..]
            }
            if input.length() > 0 {
                let partial_block: [byte; GCM_BLOCK_SIZE] = ([byte; 16])::zero()
                partial_block[..].copy_from(input)
                if not yield(partial_block[..]) {
                    return
                }
            }
        }
    }
    for block in block_iterator {
        for i in 0..<4 {
            y[3 - i] ^= byteorder::be_uint32(block[i * 4..<i * 4 + 4])
        }
        let mutable z_lo: [uint64; 3] = ([uint64; 3])::zero()
        let mutable z_hi: [uint64; 3] = ([uint64; 3])::zero()
        let mutable z_sum: [uint64; 3] = ([uint64; 3])::zero()
        z_lo[0] = ghash_mul(y[0], h[0])
        z_hi[0] = ghash_mul(y[1], h[1])
        z_sum[0] = ghash_mul(y[0] ^ y[1], h[0] ^ h[1])
        z_lo[1] = ghash_mul(y[2], h[2])
        z_hi[1] = ghash_mul(y[3], h[3])
        z_sum[1] = ghash_mul(y[2] ^ y[3], h[2] ^ h[3])
        z_lo[2] = ghash_mul(y[0] ^ y[2], h[0] ^ h[2])
        z_hi[2] = ghash_mul(y[1] ^ y[3], h[1] ^ h[3])
        z_sum[2] = ghash_mul(y[0] ^ y[2] ^ (y[1] ^ y[3]), h[0] ^ h[2] ^ (h[1] ^ h[3]))
        let mutable result: [[uint64; 2]; 3] = ([[uint64; 2]; 3])::zero()
        for i in 0..<3 {
            let mid = z_sum[i] ^ z_lo[i] ^ z_hi[i]
            result[i][0] = z_lo[i] ^ (mid << 32)
            result[i][1] = z_hi[i] ^ (mid >> 32)
        }
        result[2][0] ^= result[0][0] ^ result[1][0]
        result[2][1] ^= result[0][1] ^ result[1][1]
        result[0][1] ^= result[2][0]
        result[1][0] ^= result[2][1]
        let mutable z: [uint64; 4] = ([uint64; 4])::zero()
        z[0] = result[0][0] << 1
        z[1] = (result[0][1] << 1) | (result[0][0] >> 63)
        z[2] = (result[1][0] << 1) | (result[0][1] >> 63)
        z[3] = (result[1][1] << 1) | (result[1][0] >> 63)
        for i in 0..<2 {
            let lw = z[i]
            z[i + 2] ^= lw ^ (lw >> 1) ^ (lw >> 2) ^ (lw >> 7)
            z[i + 1] ^= (lw << 63) ^ (lw << 62) ^ (lw << 57)
        }
        (y[0], y[1], y[2], y[3]) = (z[2] as uint32, (z[2] >> 32) as uint32, z[3] as uint32, (z[3] >> 32) as uint32)
    }
    for i in 0..<4 {
        byteorder::be_put_uint32(out[i * 4..<i * 4 + 4], y[3 - i])
    }
}
