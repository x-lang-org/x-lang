// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/cmac_wycheproof_test.go
module fipstest

import bytes
import crypto.internal.cryptotest.wycheproof
import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm
import testing

export function test_cmac_wycheproof(mutable t: &testing::T) {
    const FILE = "aes_cmac_test.json"
    let mutable testdata = wycheproof::MacTestSchemaV1Json {}
    wycheproof::load_vector_file(t, FILE, &testdata)
    for tg in testdata.test_groups {
        when tg.key_size is {
            128 | 192 | 256 => {
            }
            _ => {
                continue
            }
        }
        if tg.tag_size != 128 {
            continue
        }
        for tv in tg.tests {
            t.run(wycheproof::test_name(FILE, tv), function(mutable t: &testing::T) {
                t.parallel()
                let key = wycheproof::must_decode_hex(tv.key)
                let msg = wycheproof::must_decode_hex(tv.msg)
                let expected_tag = wycheproof::must_decode_hex(tv.tag)
                let want_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                let (b, err) = aes::new(key)
                if err != nil {
                    t.common.fatalf("aes.New: %v", err)
                }
                let mutable c = gcm::new_cmac(b)
                let tag = c.mac(msg)
                if bytes::equal(tag[..], expected_tag) {
                    if not want_pass {
                        t.common.errorf("expected failure but tag matched")
                    }
                } else {
                    if want_pass {
                        t.common.errorf("tag mismatch: got %x, want %x", tag[..], expected_tag)
                    }
                }
            })
        }
    }
}
