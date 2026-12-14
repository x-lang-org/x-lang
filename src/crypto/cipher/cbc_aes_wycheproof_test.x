// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/cbc_aes_wycheproof_test.go
module cipher_test

import crypto.aes
import crypto.cipher
import crypto.internal.cryptotest
import crypto.internal.cryptotest.wycheproof
import encoding.hex
import testing

export function test_cbcaes_wycheproof(t: &testing::T) {
    cryptotest::test_all_implementations(t, "aes", function(mutable t: &testing::T) {
        let file = "aes_cbc_pkcs5_test.json"
        let mutable testdata = wycheproof::IndCpaTestSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let (block, err) = aes::new_cipher(wycheproof::must_decode_hex(tv.key))
                    if err != nil {
                        t.common.fatalf("NewCipher: %v", err)
                    }
                    let mode = cipher::new_cbc_decrypter(block, wycheproof::must_decode_hex(tv.iv))
                    let mutable ct = wycheproof::must_decode_hex(tv.ct)
                    if ct.length() % aes::BLOCK_SIZE != 0 {
                        t.common.fatalf("ciphertext is not a multiple of the block size")
                    }
                    mode.crypt_blocks(ct, ct)
                    for flag in tv.flags {
                        if flag == "BadPadding" or flag == "NoPadding" {
                            return
                        }
                    }
                    if not wycheproof::should_pass(t, tv.result, tv.flags, nil) {
                        t.common.fatalf("unexpected invalid test (not BadPadding/NoPadding)")
                    }
                    let padding = ct[ct.length() - 1]
                    let padding_num = padding as integer
                    {
                        let mutable i = padding_num
                        while i > 0 {
                            if ct[ct.length() - i] != padding {
                                t.common.fatalf("bad padding at index=%d of %v", i, ct)
                            }
                            i -= 1
                        }
                    }
                    ct = ct[..<ct.length() - padding_num]
                    {
                        let got = hex::encode_to_string(ct)
                        let want = tv.msg
                        if got != want {
                            t.common.errorf("decoded ciphertext not equal: %s, want %s", got, want)
                        }
                    }
                })
            }
        }
    })
}
