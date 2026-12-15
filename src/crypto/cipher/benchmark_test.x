// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/cipher/benchmark_test.x
module cipher_test

import crypto.aes
import crypto.cipher
import strconv
import testing

function benchmark_aesgcm_seal(mutable b: &testing::B, buf: [byte], key_size: integer) {
    b.report_allocs()
    b.set_bytes(buf.length() as int64)
    let key = ([byte])::with_length(key_size)
    let nonce: [byte; 12] = ([byte; 12])::zero()
    let ad: [byte; 13] = ([byte; 13])::zero()
    let (aes, _) = aes::new_cipher(key[..])
    let (aesgcm, _) = cipher::new_gcm(aes)
    let mutable out: [byte] = nil
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            out = aesgcm.seal(out[..<0], nonce[..], buf, ad[..])
            i += 1
        }
    }
}

function benchmark_aesgcm_open(mutable b: &testing::B, buf: [byte], key_size: integer) {
    b.report_allocs()
    b.set_bytes(buf.length() as int64)
    let key = ([byte])::with_length(key_size)
    let nonce: [byte; 12] = ([byte; 12])::zero()
    let ad: [byte; 13] = ([byte; 13])::zero()
    let (aes, _) = aes::new_cipher(key[..])
    let (aesgcm, _) = cipher::new_gcm(aes)
    let mutable out: [byte] = nil
    let ct = aesgcm.seal(nil, nonce[..], buf[..], ad[..])
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            (out, _) = aesgcm.open(out[..<0], nonce[..], ct, ad[..])
            i += 1
        }
    }
}

export function benchmark_aesgcm(mutable b: &testing::B) {
    for length in (([integer]) { 64, 1350, 8 * 1024 }) {
        b.run("Open-128-" + strconv::itoa(length), function(b: &testing::B) {
            benchmark_aesgcm_open(b, ([byte])::with_length(length), 128 / 8)
        })
        b.run("Seal-128-" + strconv::itoa(length), function(b: &testing::B) {
            benchmark_aesgcm_seal(b, ([byte])::with_length(length), 128 / 8)
        })
        b.run("Open-256-" + strconv::itoa(length), function(b: &testing::B) {
            benchmark_aesgcm_open(b, ([byte])::with_length(length), 256 / 8)
        })
        b.run("Seal-256-" + strconv::itoa(length), function(b: &testing::B) {
            benchmark_aesgcm_seal(b, ([byte])::with_length(length), 256 / 8)
        })
    }
}

function benchmark_aes_stream(mutable b: &testing::B, mode: (cipher::Block, [byte]) -> cipher::Stream, buf: [byte], key_size: integer) {
    b.set_bytes(buf.length() as int64)
    let key = ([byte])::with_length(key_size)
    let iv: [byte; 16] = ([byte; 16])::zero()
    let (aes, _) = aes::new_cipher(key)
    let stream = mode(aes, iv[..])
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            stream.xor_key_stream(buf, buf)
            i += 1
        }
    }
}

// If we test exactly 1K blocks, we would generate exact multiples of
// the cipher's block size, and the cipher stream fragments would
// always be wordsize aligned, whereas non-aligned is a more typical
// use-case.
const ALMOST1_K = 1024 - 5

const ALMOST8_K = 8 * 1024 - 5

export function benchmark_aesctr(mutable b: &testing::B) {
    for key_bits in (([integer]) { 128, 192, 256 }) {
        let key_size = key_bits / 8
        b.run(strconv::itoa(key_bits), function(mutable b: &testing::B) {
            b.run("50", function(b: &testing::B) {
                benchmark_aes_stream(b, cipher::new_ctr, ([byte])::with_length(50), key_size)
            })
            b.run("1K", function(b: &testing::B) {
                benchmark_aes_stream(b, cipher::new_ctr, ([byte])::with_length(ALMOST1_K), key_size)
            })
            b.run("8K", function(b: &testing::B) {
                benchmark_aes_stream(b, cipher::new_ctr, ([byte])::with_length(ALMOST8_K), key_size)
            })
        })
    }
}

export function benchmark_aescbc_encrypt1_k(mutable b: &testing::B) {
    let buf = ([byte])::with_length(1024)
    b.set_bytes(buf.length() as int64)
    let key: [byte; 16] = ([byte; 16])::zero()
    let iv: [byte; 16] = ([byte; 16])::zero()
    let (aes, _) = aes::new_cipher(key[..])
    let cbc = cipher::new_cbc_encrypter(aes, iv[..])
    {
        let mutable i = 0
        while i < b.n {
            cbc.crypt_blocks(buf, buf)
            i += 1
        }
    }
}

export function benchmark_aescbc_decrypt1_k(mutable b: &testing::B) {
    let buf = ([byte])::with_length(1024)
    b.set_bytes(buf.length() as int64)
    let key: [byte; 16] = ([byte; 16])::zero()
    let iv: [byte; 16] = ([byte; 16])::zero()
    let (aes, _) = aes::new_cipher(key[..])
    let cbc = cipher::new_cbc_decrypter(aes, iv[..])
    {
        let mutable i = 0
        while i < b.n {
            cbc.crypt_blocks(buf, buf)
            i += 1
        }
    }
}
