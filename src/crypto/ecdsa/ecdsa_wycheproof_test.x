// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdsa/ecdsa_wycheproof_test.go
module ecdsa_test

import crypto.ecdsa
import crypto.internal.cryptotest.wycheproof
import crypto.x509
import fmt
import testing

export function test_ecdsa_wycheproof(mutable t: &testing::T) {
    let curve_and_hashes = {
        "secp224r1": ["sha224", "sha256", "sha512", "sha3_224", "sha3_256", "sha3_512"],
        "secp256r1": ["sha256", "sha512", "sha3_256", "sha3_512"],
        "secp384r1": ["sha256", "sha384", "sha512", "sha3_384", "sha3_512"],
        "secp521r1": ["sha512", "sha3_512"],
    }
    let mutable files: [string] = nil
    for (c, hashes) in curve_and_hashes {
        for h in hashes {
            files = files.appending(fmt::sprintf("ecdsa_%s_%s_test.json", c, h))
        }
    }
    let parse_spki_pub = function(p: [byte]) -> (&ecdsa::PublicKey, Error) {
        let (pub_key_any, err) = x509::parse_pkix_public_key(p)
        if err != nil {
            return (nil, err)
        }
        let (ecdsa_pub, ok) = try_as<&ecdsa::PublicKey>(pub_key_any)
        if not ok {
            return (nil, fmt::errorf("unexpected key type %T", pub_key_any))
        }
        return (ecdsa_pub, nil)
    }
    for file in files {
        let mutable testdata = wycheproof::EcdsaVerifySchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for (tg_idx, tg) in testdata.test_groups {
            let (pubkey, err) = parse_spki_pub(wycheproof::must_decode_hex(tg.public_key_der))
            if err != nil {
                t.common.fatalf("test group %d invalid DER encoded public key: %v", tg_idx + 1, err)
            }
            let h = wycheproof::parse_hash(tg.sha)
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let h = h.new()
                    h.write(wycheproof::must_decode_hex(tv.msg))
                    let got = ecdsa::verify_asn1(pubkey, h.sum(nil), wycheproof::must_decode_hex(tv.sig))
                    {
                        let want = wycheproof::should_pass(t, tv.result, tv.flags, nil)
                        if got != want {
                            t.common.errorf("VerifyASN1 wanted success: %t", want)
                        }
                    }
                })
            }
        }
    }
}
