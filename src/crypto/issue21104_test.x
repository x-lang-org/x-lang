// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/issue21104_test.go
module crypto_test

import crypto.aes
import crypto.cipher
import crypto.rc4
import testing

export function test_rc4_out_of_bounds_write(t: &testing::T) {
    let cipher_text: [byte] = [238, 41, 187, 114, 151, 2, 107, 13, 178, 63]
    let (cipher, err) = rc4::new_cipher([0])
    if err != nil {
        panic(err)
    }
    test(t, "RC4", cipher_text, cipher.xor_key_stream)
}

export function test_ctr_out_of_bounds_write(t: &testing::T) {
    test_block(t, "CTR", cipher::new_ctr)
}

export function test_ofb_out_of_bounds_write(t: &testing::T) {
    test_block(t, "OFB", cipher::new_ofb)
}

export function test_cfb_encrypt_out_of_bounds_write(t: &testing::T) {
    test_block(t, "CFB Encrypt", cipher::new_cfb_encrypter)
}

export function test_cfb_decrypt_out_of_bounds_write(t: &testing::T) {
    test_block(t, "CFB Decrypt", cipher::new_cfb_decrypter)
}

function test_block(t: &testing::T, name: string, new_cipher: (cipher::Block, [byte]) -> cipher::Stream) {
    let cipher_text: [byte] = [86, 216, 121, 231, 219, 191, 26, 12, 176, 117]
    let iv: [byte; 16] = ([byte; 16])::zero()
    let key: [byte; 16] = ([byte; 16])::zero()
    let (block, err) = aes::new_cipher(key[..])
    if err != nil {
        panic(err)
    }
    let stream = new_cipher(block, iv[..])
    test(t, name, cipher_text, stream.xor_key_stream)
}

function test(mutable t: &testing::T, name: string, cipher_text: [byte], xor: ([byte], [byte]) -> unit) {
    let want = "abcdefghij"
    let plain_text = want as [byte]
    let shorter_len = cipher_text.length() / 2
    defer function() {
        let err = recover()
        if err == nil {
            t.common.errorf("%v XORKeyStream expected to panic on len(dst) < len(src), but didn't", name)
        }
        const PLAIN = "0123456789"
        if plain_text[shorter_len] == PLAIN[shorter_len] {
            t.common.errorf("%v XORKeyStream did out of bounds write, want %v, got %v", name, want, plain_text as string)
        }
    }()
    xor(plain_text[..<shorter_len], cipher_text)
}
