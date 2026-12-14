// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/drbg/ctrdrbg.go
module drbg

import crypto.internal.fips140
import crypto.internal.fips140.aes
import crypto.internal.fips140.subtle
import crypto.internal.fips140deps.byteorder
import math.bits

// Counter is an SP 800-90A Rev. 1 CTR_DRBG instantiated with AES-256.
// Per Table 3, it has a security strength of 256 bits, a seed size of 384 bits,
// a counter length of 128 bits, a reseed interval of 2^48 requests, and a
// maximum request size of 2^19 bits (2^16 bytes, 64 KiB).
// We support a narrow range of parameters that fit the needs of our RNG:
// AES-256, no derivation function, no personalization string, no prediction
// resistance, and 384-bit additional input.
// WARNING: this type provides tightly scoped support for the DRBG
// functionality we need for FIPS 140-3 _only_. This type _should not_ be used
// outside of the FIPS 140-3 module for any other use.
// In particular, as documented, Counter does not support the derivation
// function, or personalization strings which are necessary for safely using
// this DRBG for generic purposes without leaking sensitive values.
export struct Counter {
    c: aes::CTR,
    reseed_counter: uint64,
}

const KEY_SIZE = 256 / 8

export const SEED_SIZE = KEY_SIZE + aes::BLOCK_SIZE

const RESEED_INTERVAL = 1 << 48

const MAX_REQUEST_SIZE = (1 << 19) / 8

export function new_counter(entropy: &[byte; SEED_SIZE]) -> &Counter {
    fips140::record_approved()
    let k = ([byte])::with_length(KEY_SIZE)
    let mutable v = ([byte])::with_length(aes::BLOCK_SIZE)
    v[v.length() - 1] = 1
    let (cipher, err) = aes::new(k)
    if err != nil {
        panic(err)
    }
    let mutable c = &Counter {}
    c.c = *aes::new_ctr(cipher, v)
    c.update(entropy)
    c.reseed_counter = 1
    return c
}

function (mutable c: &Counter).update(seed: &[byte; SEED_SIZE]) {
    let temp = ([byte])::with_length(SEED_SIZE)
    c.c.xor_key_stream(temp, seed[..])
    let k = temp[..<KEY_SIZE]
    let v = temp[KEY_SIZE..]
    increment(v as &[byte; aes::BLOCK_SIZE])
    let (cipher, err) = aes::new(k)
    if err != nil {
        panic(err)
    }
    c.c = *aes::new_ctr(cipher, v)
}

function increment(v: &[byte; aes::BLOCK_SIZE]) {
    let mutable hi = byteorder::be_uint64(v[..<8])
    let mutable lo = byteorder::be_uint64(v[8..])
    let mutable c: uint64 = 0
    (lo, c) = bits::add64(lo, 1, 0)
    (hi, _) = bits::add64(hi, 0, c)
    byteorder::be_put_uint64(v[..<8], hi)
    byteorder::be_put_uint64(v[8..], lo)
}

export function (mutable c: &Counter).reseed(entropy: &[byte; SEED_SIZE], additional_input: &[byte; SEED_SIZE]) {
    fips140::record_approved()
    let mutable seed: [byte; SEED_SIZE] = ([byte; 48])::zero()
    subtle::xor_bytes(seed[..], entropy[..], additional_input[..])
    c.update(&seed)
    c.reseed_counter = 1
}

// Counter.generate produces at most maxRequestSize bytes of random data in out.
export function (mutable c: &Counter).generate(out: [byte], mutable additional_input: &[byte; SEED_SIZE]) -> boolean {
    fips140::record_approved()
    if out.length() > MAX_REQUEST_SIZE {
        panic("crypto/drbg: internal error: request size exceeds maximum")
    }
    if c.reseed_counter > RESEED_INTERVAL {
        return true
    }
    if additional_input != nil {
        c.update(additional_input)
    } else {
        additional_input = &([byte; SEED_SIZE])::zero()
    }
    out.clear()
    c.c.xor_key_stream(out, out)
    aes::round_to_block(&c.c)
    c.update(additional_input)
    c.reseed_counter += 1
    return false
}
