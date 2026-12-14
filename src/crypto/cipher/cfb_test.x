// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/cfb_test.go
module cipher_test

import bytes
import crypto.aes
import crypto.cipher
import crypto.des
import crypto.internal.cryptotest
import crypto.rand
import encoding.hex
import fmt
import testing

// cfb_tests contains the test vectors from
// https://csrc.nist.gov/publications/nistpubs/800-38a/sp800-38a.pdf, section
// F.3.13.
let cfb_tests: [struct { key: string, iv: string, plaintext: string, ciphertext: string }] = [struct { key: string, iv: string, plaintext: string, ciphertext: string } {
    key: "2b7e151628aed2a6abf7158809cf4f3c",
    iv: "000102030405060708090a0b0c0d0e0f",
    plaintext: "6bc1bee22e409f96e93d7e117393172a",
    ciphertext: "3b3fd92eb72dad20333449f8e83cfb4a",
}, struct { key: string, iv: string, plaintext: string, ciphertext: string } {
    key: "2b7e151628aed2a6abf7158809cf4f3c",
    iv: "3B3FD92EB72DAD20333449F8E83CFB4A",
    plaintext: "ae2d8a571e03ac9c9eb76fac45af8e51",
    ciphertext: "c8a64537a0b3a93fcde3cdad9f1ce58b",
}, struct { key: string, iv: string, plaintext: string, ciphertext: string } {
    key: "2b7e151628aed2a6abf7158809cf4f3c",
    iv: "C8A64537A0B3A93FCDE3CDAD9F1CE58B",
    plaintext: "30c81c46a35ce411e5fbc1191a0a52ef",
    ciphertext: "26751f67a3cbb140b1808cf187a4f4df",
}, struct { key: string, iv: string, plaintext: string, ciphertext: string } {
    key: "2b7e151628aed2a6abf7158809cf4f3c",
    iv: "26751F67A3CBB140B1808CF187A4F4DF",
    plaintext: "f69f2445df4f9b17ad2b417be66c3710",
    ciphertext: "c04b05357c5d1c0eeac4c66f9ff7f2e6",
}]

export function test_cfb_vectors(mutable t: &testing::T) {
    for (i, test) in cfb_tests {
        let (key, mutable err) = hex::decode_string(test.key)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable iv: [byte] = nil
        (iv, err) = hex::decode_string(test.iv)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable plaintext: [byte] = nil
        (plaintext, err) = hex::decode_string(test.plaintext)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable expected: [byte] = nil
        (expected, err) = hex::decode_string(test.ciphertext)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable block: cipher::Block = nil
        (block, err) = aes::new_cipher(key)
        if err != nil {
            t.common.fatal(err)
        }
        let ciphertext = ([byte])::with_length(plaintext.length())
        let cfb = cipher::new_cfb_encrypter(block, iv)
        cfb.xor_key_stream(ciphertext, plaintext)
        if not bytes::equal(ciphertext, expected) {
            t.common.errorf("#%d: wrong output: got %x, expected %x", i, ciphertext, expected)
        }
        let cfbdec = cipher::new_cfb_decrypter(block, iv)
        let plaintext_copy = ([byte])::with_length(ciphertext.length())
        cfbdec.xor_key_stream(plaintext_copy, ciphertext)
        if not bytes::equal(plaintext_copy, plaintext) {
            t.common.errorf("#%d: wrong plaintext: got %x, expected %x", i, plaintext_copy, plaintext)
        }
    }
}

export function test_cfb_inverse(mutable t: &testing::T) {
    let (block, err) = aes::new_cipher(common_key128)
    if err != nil {
        t.common.error(err)
        return
    }
    let plaintext = "this is the plaintext. this is the plaintext." as [byte]
    let iv = ([byte])::with_length(block.block_size())
    rand::reader.read(iv)
    let cfb = cipher::new_cfb_encrypter(block, iv)
    let ciphertext = ([byte])::with_length(plaintext.length())
    ciphertext.copy_from(plaintext)
    cfb.xor_key_stream(ciphertext, ciphertext)
    let cfbdec = cipher::new_cfb_decrypter(block, iv)
    let plaintext_copy = ([byte])::with_length(plaintext.length())
    plaintext_copy.copy_from(ciphertext)
    cfbdec.xor_key_stream(plaintext_copy, plaintext_copy)
    if not bytes::equal(plaintext_copy, plaintext) {
        t.common.errorf("got: %x, want: %x", plaintext_copy, plaintext)
    }
}

export function test_cfb_stream(mutable t: &testing::T) {
    for keylen in [128, 192, 256] {
        t.run(fmt::sprintf("AES-%d", keylen), function(mutable t: &testing::T) {
            let rng = new_rand_reader(t)
            let key = ([byte])::with_length(keylen / 8)
            rng.read(key)
            let (block, err) = aes::new_cipher(key)
            if err != nil {
                panic(err)
            }
            t.run("Encrypter", function(t: &testing::T) {
                cryptotest::test_stream_from_block(t, block, cipher::new_cfb_encrypter)
            })
            t.run("Decrypter", function(t: &testing::T) {
                cryptotest::test_stream_from_block(t, block, cipher::new_cfb_decrypter)
            })
        })
    }
    t.run("DES", function(mutable t: &testing::T) {
        let rng = new_rand_reader(t)
        let key = ([byte])::with_length(8)
        rng.read(key)
        let (block, err) = des::new_cipher(key)
        if err != nil {
            panic(err)
        }
        t.run("Encrypter", function(t: &testing::T) {
            cryptotest::test_stream_from_block(t, block, cipher::new_cfb_encrypter)
        })
        t.run("Decrypter", function(t: &testing::T) {
            cryptotest::test_stream_from_block(t, block, cipher::new_cfb_decrypter)
        })
    })
}
