// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/cbc_test.go
module cipher_test

import crypto.aes
import crypto.cipher
import crypto.des
import crypto.internal.cryptotest
import fmt
import io
import math.rand
import testing
import time

// Test CBC Blockmode against the general cipher.BlockMode interface tester
export function test_cbc_block_mode(mutable t: &testing::T) {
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
                cryptotest::test_block_mode(t, block, cipher::new_cbc_encrypter, cipher::new_cbc_decrypter)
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
        cryptotest::test_block_mode(t, block, cipher::new_cbc_encrypter, cipher::new_cbc_decrypter)
    })
}

export function test_cbc_extra_methods(t: &testing::T) {
    let (block, _) = aes::new_cipher(([byte])::with_length(16))
    let iv = ([byte])::with_length(block.block_size())
    let mutable s = cipher::new_cbc_encrypter(block, iv)
    cryptotest::no_extra_methods(t, &s, "SetIV")
    s = cipher::new_cbc_decrypter(block, iv)
    cryptotest::no_extra_methods(t, &s, "SetIV")
}

function new_rand_reader(mutable t: &testing::T) -> io::Reader {
    let seed = time::now().unix_nano()
    t.common.logf("Deterministic RNG seed: 0x%x", seed)
    return rand::new(rand::new_source(seed))
}
