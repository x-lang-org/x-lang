// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/hkdf/hkdf_wycheproof_test.go
module hkdf_test

import bytes
import crypto.hkdf
import crypto.internal.cryptotest.wycheproof
import crypto.sha1
import crypto.sha256
import crypto.sha512
import hash
import testing

export function test_hkdf_wycheproof(mutable t: &testing::T) {
    let files_to_hash = {
        "hkdf_sha1_test.json": sha1::new,
        "hkdf_sha256_test.json": sha256::new,
        "hkdf_sha384_test.json": sha512::new384,
        "hkdf_sha512_test.json": sha512::new,
    }
    for (file, h) in files_to_hash {
        let mutable testdata = wycheproof::HkdfTestSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let ikm = wycheproof::must_decode_hex(tv.ikm)
                    let salt = wycheproof::must_decode_hex(tv.salt)
                    let info = wycheproof::must_decode_hex(tv.info) as string
                    let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    let (okm, err) = hkdf::key(h, ikm, salt, info, tv.size)
                    if not want_pass {
                        if err == nil {
                            t.common.errorf("Key succeeded for invalid vector")
                        }
                        return
                    }
                    if err != nil {
                        t.common.fatalf("Key: %v", err)
                    }
                    {
                        let expected_okm = wycheproof::must_decode_hex(tv.okm)
                        if not bytes::equal(okm, expected_okm) {
                            t.common.errorf("output key mismatch: got %x, want %x", okm, expected_okm)
                        }
                    }
                })
            }
        }
    }
}
