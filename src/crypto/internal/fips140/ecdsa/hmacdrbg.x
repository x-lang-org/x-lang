// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/ecdsa/hmacdrbg.go
module ecdsa

import bytes
import crypto.internal.fips140
import crypto.internal.fips140.hmac
import hash

// HmacDRBG is an SP 800-90A Rev. 1 HMAC_DRBG.
// It is only intended to be used to generate ECDSA nonces. Since it will be
// instantiated ex-novo for each signature, its Generate function will only be
// invoked once or twice (only for P-256, with probability 2⁻³²).
// Per Table 2, it has a reseed interval of 2^48 requests, and a maximum request
// size of 2^19 bits (2^16 bytes, 64 KiB).
struct HmacDRBG {
    new_hmac: ([byte]) -> &hmac::HMAC,
    h_k: &hmac::HMAC,
    export v: [byte],
    reseed_counter: uint64,
}

const RESEED_INTERVAL = 1 << 48

const MAX_REQUEST_SIZE = (1 << 19) / 8

// PlainPersonalizationString is used by HMAC_DRBG as-is.
type PlainPersonalizationString = [byte]

function (PlainPersonalizationString).is_personalization_string() {
}

// Each entry in blockAlignedPersonalizationString is written to the HMAC at a
// block boundary, as specified in draft-irtf-cfrg-det-sigs-with-noise-04,
// Section 4.
type BlockAlignedPersonalizationString = [[byte]]

function (BlockAlignedPersonalizationString).is_personalization_string() {
}

interface PersonalizationString {
    private function is_personalization_string()
}

function new_drbg<H: hash::Hash>(hash: () -> H, entropy: [byte], nonce: [byte], s: PersonalizationString) -> &HmacDRBG {
    fips140::record_approved()
    let mutable d = &HmacDRBG { new_hmac: function(key: [byte]) -> &hmac::HMAC {
        return hmac::new(hash, key)
    } }
    let size = hash().size()
    let mutable k = ([byte])::with_length(size)
    d.v = bytes::repeat([0x01], size)
    let mutable h = hmac::new(hash, k)
    h.write(d.v)
    h.write([0x00])
    h.write(entropy)
    h.write(nonce)
    when s is {
        PlainPersonalizationString as s => {
            h.write(s)
        }
        BlockAlignedPersonalizationString as s => {
            let mutable l = d.v.length() + 1 + entropy.length() + nonce.length()
            for b in s {
                pad000(h, l)
                h.write(b)
                l = b.length()
            }
        }
    }
    k = h.sum(k[..<0])
    h = hmac::new(hash, k)
    h.write(d.v)
    d.v = h.sum(d.v[..<0])
    h.reset()
    h.write(d.v)
    h.write([0x01])
    h.write(entropy)
    h.write(nonce)
    when s is {
        PlainPersonalizationString as s => {
            h.write(s)
        }
        BlockAlignedPersonalizationString as s => {
            let mutable l = d.v.length() + 1 + entropy.length() + nonce.length()
            for b in s {
                pad000(h, l)
                h.write(b)
                l = b.length()
            }
        }
    }
    k = h.sum(k[..<0])
    h = hmac::new(hash, k)
    h.write(d.v)
    d.v = h.sum(d.v[..<0])
    d.h_k = h
    d.reseed_counter = 1
    return d
}

// testing_only_new_drbg creates an SP 800-90A Rev. 1 HMAC_DRBG with a plain
// personalization string.
// This should only be used for ACVP testing. hmacDRBG is not intended to be
// used directly.
export function testing_only_new_drbg<H: hash::Hash>(hash: () -> H, entropy: [byte], nonce: [byte], s: [byte]) -> &HmacDRBG {
    return new_drbg(hash, entropy, nonce, s as PlainPersonalizationString)
}

function pad000(mutable h: &hmac::HMAC, written_so_far: integer) {
    let block_size = h.block_size()
    {
        let rem = written_so_far % block_size
        if rem != 0 {
            h.write(([byte])::with_length(block_size - rem))
        }
    }
}

// HmacDRBG.generate produces at most maxRequestSize bytes of random data in out.
export function (mutable d: &HmacDRBG).generate(out: [byte]) {
    fips140::record_approved()
    if out.length() > MAX_REQUEST_SIZE {
        panic("ecdsa: internal error: request size exceeds maximum")
    }
    if d.reseed_counter > RESEED_INTERVAL {
        panic("ecdsa: reseed interval exceeded")
    }
    let mutable tlen = 0
    while tlen < out.length() {
        d.h_k.reset()
        d.h_k.write(d.v)
        d.v = d.h_k.sum(d.v[..<0])
        tlen += out[tlen..].copy_from(d.v)
    }
    d.h_k.reset()
    d.h_k.write(d.v)
    d.h_k.write([0x00])
    let k = d.h_k.sum(nil)
    d.h_k = d.new_hmac(k)
    d.h_k.write(d.v)
    d.v = d.h_k.sum(d.v[..<0])
    d.reseed_counter += 1
}
