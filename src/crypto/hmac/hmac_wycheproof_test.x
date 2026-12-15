// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/hmac/hmac_wycheproof_test.x
module hmac_test

import bytes
import crypto.hmac
import crypto.internal.cryptotest.wycheproof
import crypto.sha1
import crypto.sha256
import crypto.sha3
import crypto.sha512
import hash
import testing

export function test_hmac_wycheproof(mutable t: &testing::T) {
    let files_to_hash: {string: () -> hash::Hash} = {
        "hmac_sha1_test.json": sha1::new,
        "hmac_sha224_test.json": sha256::new224,
        "hmac_sha256_test.json": sha256::new,
        "hmac_sha3_224_test.json": function() -> hash::Hash {
            return sha3::new224()
        },
        "hmac_sha3_256_test.json": function() -> hash::Hash {
            return sha3::new256()
        },
        "hmac_sha3_384_test.json": function() -> hash::Hash {
            return sha3::new384()
        },
        "hmac_sha3_512_test.json": function() -> hash::Hash {
            return sha3::new512()
        },
        "hmac_sha384_test.json": sha512::new384,
        "hmac_sha512_test.json": sha512::new,
        "hmac_sha512_224_test.json": sha512::new512_224,
        "hmac_sha512_256_test.json": sha512::new512_256,
    }
    for (file, h) in files_to_hash {
        let mutable testdata = wycheproof::MacTestSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            let tag_size = tg.tag_size / 8
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let hm = hmac::new(h, wycheproof::must_decode_hex(tv.key))
                    hm.write(wycheproof::must_decode_hex(tv.msg))
                    let computed_tag = hm.sum(nil)[..<tag_size]
                    let got = bytes::equal(wycheproof::must_decode_hex(tv.tag), computed_tag)
                    let want = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                    if want != got {
                        t.errorf("unexpected result")
                    }
                })
            }
        }
    }
}
