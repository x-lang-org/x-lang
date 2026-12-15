// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/cryptotest/chacha20poly1305_wycheproof_test.x
module cryptotest_test

import bytes
import crypto.cipher
import crypto.internal.cryptotest.wycheproof
import testing
import "golang.org/x/crypto/chacha20poly1305"

export function test_cha_cha20_poly1305_wycheproof(mutable t: &testing::T) {
    for tc in (([struct { file: string, new_cipher: ([byte]) -> (cipher::AEAD, Error) }]) { struct { file: string, new_cipher: ([byte]) -> (cipher::AEAD, Error) } { file: "chacha20_poly1305_test.json", new_cipher: chacha20poly1305::new }, struct { file: string, new_cipher: ([byte]) -> (cipher::AEAD, Error) } { file: "xchacha20_poly1305_test.json", new_cipher: chacha20poly1305::new_x } }) {
        let mutable testdata = wycheproof::AeadTestSchemaV1Json {}
        wycheproof::load_vector_file(t, tc.file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(tc.file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let (aead, mutable err) = tc.new_cipher(wycheproof::must_decode_hex(tv.key))
                    if err != nil {
                        t.fatalf("failed to construct cipher: %s", err)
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
                    let (gen_msg, _re_0_1) = aead.open(nil, iv, gen_ct, aad)
                    err = _re_0_1
                    if err != nil {
                        t.errorf("failed to decrypt generated ciphertext: %s", err)
                    }
                    if not bytes::equal(gen_msg, msg) {
                        t.errorf("unexpected roundtripped plaintext: got %x, want %x", gen_msg, msg)
                    }
                    let ct_with_tag = ct.extend(tag)
                    let (msg2, _re_1_1) = aead.open(nil, iv, ct_with_tag, aad)
                    err = _re_1_1
                    let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    if not want_pass and err == nil {
                        t.error("decryption succeeded when it should've failed")
                    } else if want_pass {
                        if err != nil {
                            t.fatalf("decryption failed: %s", err)
                        }
                        if not bytes::equal(gen_ct, ct_with_tag) {
                            t.errorf("generated ciphertext doesn't match expected: got %x, want %x", gen_ct, ct_with_tag)
                        }
                        if not bytes::equal(msg, msg2) {
                            t.errorf("decrypted ciphertext doesn't match expected: got %x, want %x", msg2, msg)
                        }
                    }
                })
            }
        }
    }
}
