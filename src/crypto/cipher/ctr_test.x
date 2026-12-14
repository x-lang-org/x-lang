// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/ctr_test.go
module cipher_test

import bytes
import crypto.aes
import crypto.cipher
import crypto.des
import crypto.internal.cryptotest
import fmt
import testing

type NoopBlock = integer

export function (b: NoopBlock).block_size() -> integer {
    return b as integer
}

export function (NoopBlock).encrypt(dst: [byte], src: [byte]) {
    dst.copy_from(src)
}

export function (NoopBlock).decrypt(dst: [byte], src: [byte]) {
    panic("unreachable")
}

function inc(mutable b: [byte]) {
    {
        let mutable i = b.length() - 1
        while i >= 0 {
            b[i] += 1
            if b[i] != 0 {
                break
            }
            i += 1
        }
    }
}

function xor(mutable a: [byte], b: [byte]) {
    for i in 0..<a.length() {
        a[i] ^= b[i]
    }
}

export function test_ctr(mutable t: &testing::T) {
    {
        let mutable size = 64
        while size <= 1024 {
            let iv = ([byte])::with_length(size)
            let ctr = cipher::new_ctr(size as NoopBlock, iv)
            let mutable src = ([byte])::with_length(1024)
            for i in 0..<src.length() {
                src[i] = 0xff
            }
            let want = ([byte])::with_length(1024)
            want.copy_from(src)
            let counter = ([byte])::with_length(size)
            {
                let mutable i = 1
                while i < want.length() / size {
                    inc(counter)
                    xor(want[i * size..<(i + 1) * size], counter)
                    i += 1
                }
            }
            let dst = ([byte])::with_length(1024)
            ctr.xor_key_stream(dst, src)
            if not bytes::equal(dst, want) {
                t.common.errorf("for size %d\nhave %x\nwant %x", size, dst, want)
            }
            size *= 2
        }
    }
}

export function test_ctr_stream(mutable t: &testing::T) {
    cryptotest::test_all_implementations(t, "aes", function(mutable t: &testing::T) {
        for keylen in [128, 192, 256] {
            t.run(fmt::sprintf("AES-%d", keylen), function(t: &testing::T) {
                let rng = new_rand_reader(t)
                let key = ([byte])::with_length(keylen / 8)
                rng.read(key)
                let (block, err) = aes::new_cipher(key)
                if err != nil {
                    panic(err)
                }
                cryptotest::test_stream_from_block(t, block, cipher::new_ctr)
            })
        }
    })
    t.run("DES", function(t: &testing::T) {
        let rng = new_rand_reader(t)
        let key = ([byte])::with_length(8)
        rng.read(key)
        let (block, err) = des::new_cipher(key)
        if err != nil {
            panic(err)
        }
        cryptotest::test_stream_from_block(t, block, cipher::new_ctr)
    })
}

export function test_ctr_extra_methods(t: &testing::T) {
    let (block, _) = aes::new_cipher(([byte])::with_length(16))
    let iv = ([byte])::with_length(block.block_size())
    let mutable s = cipher::new_ctr(block, iv)
    cryptotest::no_extra_methods(t, &s)
}
