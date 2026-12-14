// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ppc64le

// Translated from go1.27.5 src/crypto/cipher/fuzz_test.go
module cipher_test

import bytes
import crypto.aes
import crypto.cipher
import crypto.rand
import testing
import time

let cbc_aes_fuzz_tests: [struct { name: string, key: [byte] }] = [struct { name: string, key: [byte] } { name: "CBC-AES128", key: common_key128 }, struct { name: string, key: [byte] } { name: "CBC-AES192", key: common_key192 }, struct { name: string, key: [byte] } { name: "CBC-AES256", key: common_key256 }]

let mutable timeout: &time::Timer = nil

const DATALEN = 1024

export function test_fuzz(mutable t: &testing::T) {
    for ft in cbc_aes_fuzz_tests {
        let (c, _) = aes::new_cipher(ft.key)
        let mutable cbc_asm = cipher::new_cbc_encrypter(c, common_iv)
        let mutable cbc_generic = cipher::new_cbc_encrypter(wrap(c), common_iv)
        if testing::short() {
            timeout = time::new_timer(10 * time::MILLISECOND)
        } else {
            timeout = time::new_timer(2 * time::SECOND)
        }
        let indata = ([byte])::with_length(DATALEN)
        let outgeneric = ([byte])::with_length(DATALEN)
        let outdata = ([byte])::with_length(DATALEN)
        label 'fuzzencrypt:
        loop {
            wait race {
                timeout.c.receive() => {
                    break 'fuzzencrypt
                }
                _ => {
                }
            }
            rand::read(indata[..])
            cbc_generic.crypt_blocks(indata, outgeneric)
            cbc_asm.crypt_blocks(indata, outdata)
            if not bytes::equal(outdata, outgeneric) {
                t.common.fatalf("AES-CBC encryption does not match reference result: %x and %x, please report this error to security@golang.org", outdata, outgeneric)
            }
        }
        cbc_asm = cipher::new_cbc_decrypter(c, common_iv)
        cbc_generic = cipher::new_cbc_decrypter(wrap(c), common_iv)
        if testing::short() {
            timeout = time::new_timer(10 * time::MILLISECOND)
        } else {
            timeout = time::new_timer(2 * time::SECOND)
        }
        label 'fuzzdecrypt:
        loop {
            wait race {
                timeout.c.receive() => {
                    break 'fuzzdecrypt
                }
                _ => {
                }
            }
            rand::read(indata[..])
            cbc_generic.crypt_blocks(indata, outgeneric)
            cbc_asm.crypt_blocks(indata, outdata)
            if not bytes::equal(outdata, outgeneric) {
                t.common.fatalf("AES-CBC decryption does not match reference result: %x and %x, please report this error to security@golang.org", outdata, outgeneric)
            }
        }
    }
}
