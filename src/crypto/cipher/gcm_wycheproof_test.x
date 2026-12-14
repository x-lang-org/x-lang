// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/cipher/gcm_wycheproof_test.go
module cipher_test

import bytes
import crypto.aes
import crypto.cipher
import crypto.internal.cryptotest
import crypto.internal.cryptotest.wycheproof
import testing

export function test_gcm_wycheproof(t: &testing::T) {
    cryptotest::test_all_implementations(t, "gcm", function(mutable t: &testing::T) {
        let file = "aes_gcm_test.json"
        let mutable testdata = wycheproof::AeadTestSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let (aes_cipher, mutable err) = aes::new_cipher(wycheproof::must_decode_hex(tv.key))
                    if err != nil {
                        t.common.fatalf("failed to construct cipher: %s", err)
                    }
                    let mutable aead: cipher::AEAD = nil
                    (aead, err) = cipher::new_gcm(aes_cipher)
                    if err != nil {
                        t.common.fatalf("failed to construct cipher: %s", err)
                    }
                    let iv = wycheproof::must_decode_hex(tv.iv)
                    let tag = wycheproof::must_decode_hex(tv.tag)
                    let ct = wycheproof::must_decode_hex(tv.ct)
                    let msg = wycheproof::must_decode_hex(tv.msg)
                    let aad = wycheproof::must_decode_hex(tv.aad)
                    if iv.length() != aead.nonce_size() {
                        let ct_with_tag = ct.extend(tag)
                        wycheproof::must_panic(t, "Seal", function() {
                            aead.seal(nil, iv, msg, aad)
                        })
                        wycheproof::must_panic(t, "Open", function() {
                            aead.open(nil, iv, ct_with_tag, aad)
                        })
                        return
                    }
                    let gen_ct = aead.seal(nil, iv, msg, aad)
                    let mutable gen_msg: [byte] = nil
                    (gen_msg, err) = aead.open(nil, iv, gen_ct, aad)
                    if err != nil {
                        t.common.errorf("failed to decrypt generated ciphertext: %s", err)
                    }
                    if not bytes::equal(gen_msg, msg) {
                        t.common.errorf("unexpected roundtripped plaintext: got %x, want %x", gen_msg, msg)
                    }
                    let ct_with_tag = ct.extend(tag)
                    let mutable msg2: [byte] = nil
                    (msg2, err) = aead.open(nil, iv, ct_with_tag, aad)
                    let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    if not want_pass and err == nil {
                        t.common.error("decryption succeeded when it should've failed")
                    } else if want_pass {
                        if err != nil {
                            t.common.fatalf("decryption failed: %s", err)
                        }
                        if not bytes::equal(gen_ct, ct_with_tag) {
                            t.common.errorf("generated ciphertext doesn't match expected: got %x, want %x", gen_ct, ct_with_tag)
                        }
                        if not bytes::equal(msg, msg2) {
                            t.common.errorf("decrypted ciphertext doesn't match expected: got %x, want %x", msg2, msg)
                        }
                    }
                })
            }
        }
    })
}
