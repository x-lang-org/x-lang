// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/dsa/dsa_wycheproof_test.x
module dsa_test

import crypto.dsa
import crypto.internal.cryptotest.wycheproof
import crypto.x509
import math.big
import testing
import "golang.org/x/crypto/cryptobyte"
import "golang.org/x/crypto/cryptobyte/asn1"

export function test_dsa_wycheproof(mutable t: &testing::T) {
    let flags_should_pass: {string: boolean} = { "MissingZero": false }
    for file in (([string]) { "dsa_2048_224_sha224_test.json", "dsa_2048_224_sha256_test.json", "dsa_2048_256_sha256_test.json", "dsa_3072_256_sha256_test.json" }) {
        let mutable testdata = wycheproof::DsaVerifySchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            let (raw_pub, err) = x509::parse_pkix_public_key(wycheproof::must_decode_hex(tg.public_key_der))
            if err != nil {
                t.fatalf("failed to parse DER encoded public key: %v", err)
            }
            let mutable pub = assert_as<&dsa::PublicKey>(raw_pub)
            let h = wycheproof::parse_hash(tg.sha)
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    let h = h.new()
                    h.write(wycheproof::must_decode_hex(tv.msg))
                    let mutable hashed = h.sum(nil)
                    hashed = hashed[..<pub.parameters.q.bit_len() / 8]
                    let got = verify_asn1(pub, hashed, wycheproof::must_decode_hex(tv.sig))
                    {
                        let want = wycheproof::should_pass(t, tv.result, tv.flags, flags_should_pass)
                        if got != want {
                            t.errorf("wanted success: %t", want)
                        }
                    }
                })
            }
        }
    }
}

function verify_asn1(pub: &dsa::PublicKey, hash: [byte], sig: [byte]) -> boolean {
    let r = &big::Int {}
    let s = &big::Int {}
    let mutable inner: cryptobyte::StringValue = nil
    let mutable input = sig as cryptobyte::StringValue
    if not input.read_asn1(&inner, asn1::SEQUENCE) or not input.empty() or not inner.read_asn1_integer(r) or not inner.read_asn1_integer(s) or not inner.empty() {
        return false
    }
    return dsa::verify(pub, hash, r, s)
}
