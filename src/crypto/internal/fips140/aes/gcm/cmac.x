// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/aes/gcm/cmac.go
module gcm

import crypto.internal.fips140
import crypto.internal.fips140.aes
import crypto.internal.fips140.subtle
import unsafe as _

// CMAC implements the CMAC mode from NIST SP 800-38B.
// It is optimized for use in Counter KDF (SP 800-108r1) and XAES-256-GCM
// (https://c2sp.org/XAES-256-GCM), rather than for exposing it to applications
// as a stand-alone MAC.
export struct CMAC {
    b: aes::Block,
    k1: [byte; aes::BLOCK_SIZE],
    k2: [byte; aes::BLOCK_SIZE],
}

//go:linkname new_cmac crypto/internal/fips140/aes/gcm.NewCMAC
export function new_cmac(b: &aes::Block) -> &CMAC {
    let mutable c = &CMAC { b: *b }
    c.derive_subkeys()
    return c
}

function (mutable c: &CMAC).derive_subkeys() {
    aes::encrypt_block_internal(&c.b, c.k1[..], c.k1[..])
    let mutable msb = shift_left(&c.k1)
    c.k1[c.k1.length() - 1] ^= msb * 0b10000111
    c.k2 = c.k1
    msb = shift_left(&c.k2)
    c.k2[c.k2.length() - 1] ^= msb * 0b10000111
}

export function (mutable c: &CMAC).mac(mutable m: [byte]) -> [byte; aes::BLOCK_SIZE] {
    fips140::record_approved()
    _ = c.b
    let mutable x: [byte; aes::BLOCK_SIZE] = ([byte; 16])::zero()
    if m.length() == 0 {
        x = c.k2
        x[m.length()] ^= 0b10000000
        aes::encrypt_block_internal(&c.b, x[..], x[..])
        return x
    }
    while m.length() >= aes::BLOCK_SIZE {
        subtle::xor_bytes(x[..], m[..<aes::BLOCK_SIZE], x[..])
        if m.length() == aes::BLOCK_SIZE {
            subtle::xor_bytes(x[..], c.k1[..], x[..])
        }
        aes::encrypt_block_internal(&c.b, x[..], x[..])
        m = m[aes::BLOCK_SIZE..]
    }
    if m.length() > 0 {
        subtle::xor_bytes(x[..], m, x[..])
        subtle::xor_bytes(x[..], c.k2[..], x[..])
        x[m.length()] ^= 0b10000000
        aes::encrypt_block_internal(&c.b, x[..], x[..])
    }
    return x
}

//go:linkname shift_left crypto/internal/fips140/aes/gcm.shiftLeft
// shift_left sets x to x << 1, and returns MSB₁(x).
function shift_left(mutable x: &[byte; aes::BLOCK_SIZE]) -> byte {
    let mutable msb: byte = 0
    {
        let mutable i = x.length() - 1
        while i >= 0 {
            (msb, x[i]) = (x[i] >> 7, (x[i] << 1) | msb)
            i -= 1
        }
    }
    return msb
}
