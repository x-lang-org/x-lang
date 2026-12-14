// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/pbkdf2/pbkdf2_wycheproof_test.go
module pbkdf2_test

import bytes
import crypto.internal.cryptotest.wycheproof
import crypto.pbkdf2
import crypto.sha1
import crypto.sha256
import crypto.sha512
import hash
import testing

export function test_wycheproof(mutable t: &testing::T) {
    let files_to_hash = {
        "pbkdf2_hmacsha1_test.json": sha1::new,
        "pbkdf2_hmacsha224_test.json": sha256::new224,
        "pbkdf2_hmacsha256_test.json": sha256::new,
        "pbkdf2_hmacsha384_test.json": sha512::new384,
        "pbkdf2_hmacsha512_test.json": sha512::new,
    }
    for (file, h) in files_to_hash {
        let mutable testdata = wycheproof::PbkdfTestSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let password = wycheproof::must_decode_hex(tv.password)
                    let salt = wycheproof::must_decode_hex(tv.salt)
                    let expected_dk = wycheproof::must_decode_hex(tv.dk)
                    let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (dk, err) = pbkdf2::key(h, password as string, salt, tv.iteration_count, tv.dk_len)
                    if err != nil {
                        if want_pass {
                            t.common.fatalf("Key: %v", err)
                        }
                        return
                    }
                    if not want_pass {
                        t.common.fatalf("Key unexpectedly succeeded")
                        return
                    }
                    if not bytes::equal(dk, expected_dk) {
                        t.common.errorf("derived key mismatch: got %x, want %x", dk, expected_dk)
                    }
                })
            }
        }
    }
}
