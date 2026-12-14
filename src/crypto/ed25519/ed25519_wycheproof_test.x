// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ed25519/ed25519_wycheproof_test.go
module ed25519_test

import crypto.ed25519
import crypto.internal.cryptotest.wycheproof
import crypto.x509
import fmt
import testing

export function test_ed25519_wycheproof(mutable t: &testing::T) {
    let file = "ed25519_test.json"
    let mutable testdata = wycheproof::EddsaVerifySchemaV1Json {}
    wycheproof::load_vector_file(t, file, &testdata)
    let parse_spki_pub = function(p: [byte]) -> (ed25519::PublicKey, Error) {
        let (pub_key_any, err) = x509::parse_pkix_public_key(p)
        if err != nil {
            return (nil, err)
        }
        let (pub, ok) = try_as<ed25519::PublicKey>(pub_key_any)
        if not ok {
            return (nil, fmt::errorf("unexpected key type %T", pub_key_any))
        }
        return (pub, nil)
    }
    for (tg_idx, tg) in testdata.test_groups {
        let (pubkey, err) = parse_spki_pub(wycheproof::must_decode_hex(tg.public_key_der))
        if err != nil {
            t.common.fatalf("test group %d invalid DER encoded public key: %v", tg_idx + 1, err)
        }
        for tv in tg.tests {
            t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                t.parallel()
                let got = ed25519::verify(pubkey, wycheproof::must_decode_hex(tv.msg), wycheproof::must_decode_hex(tv.sig))
                let want = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                if got != want {
                    t.common.errorf("Verify wanted success: %t", want)
                }
            })
        }
    }
}
