// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/crypto/ecdh/ecdh_wycheproof_test.x
module ecdh_test

import bytes
import crypto.ecdh
import crypto.ecdsa
import crypto.internal.cryptotest.wycheproof
import crypto.x509
import fmt
import testing

export function test_secp_ecdh_wycheproof(mutable t: &testing::T) {
    let flags_should_pass: {string: boolean} = { "CompressedPoint": false, "CompressedPublic": false }
    let curve_to_curve: {string: ecdh::Curve} = { "secp256r1": ecdh::p256(), "secp384r1": ecdh::p384(), "secp521r1": ecdh::p521() }
    let curve_to_key_size: {string: integer} = { "secp256r1": 32, "secp384r1": 48, "secp521r1": 66 }
    for file in (([string]) { "ecdh_secp256r1_ecpoint_test.json", "ecdh_secp384r1_ecpoint_test.json", "ecdh_secp521r1_ecpoint_test.json" }) {
        let mutable testdata = wycheproof::EcdhEcpointTestSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            {
                let (_, ok) = curve_to_curve[tg.curve]
                if not ok {
                    continue
                }
            }
            let curve = curve_to_curve[tg.curve]
            let key_size = curve_to_key_size[tg.curve]
            for tv in tg.tests {
                let test_name = wycheproof::test_name(file, tv)
                let tv = EcdhWycheproofTV {
                    tc_id: tv.tc_id,
                    comment: tv.comment,
                    flags: tv.flags,
                    result: tv.result,
                    public: tv.public,
                    private: tv.private,
                    shared: tv.shared,
                }
                t.run(test_name, function(mutable t: &testing::T) {
                    t.parallel()
                    run_ecdh_wycheproof_test(t, curve, key_size, flags_should_pass, tv, curve.new_public_key)
                })
            }
        }
    }
}

export function test_secp_ecdhspki_wycheproof(mutable t: &testing::T) {
    let flags_should_pass: {string: boolean} = {
        "CompressedPublic": false,
        "CompressedPoint": false,
        "UnnamedCurve": false,
        "WrongOrder": false,
        "UnusedParam": false,
        "ModifiedGenerator": false,
        "ModifiedCofactor": false,
        "ModifiedCurveParameter": false,
        "NoCofactor": false,
        "Modified curve parameter": false,
        "InvalidAsn": false,
    }
    let parse_spki_pub = function(p: [byte]) -> (&ecdh::PublicKey, Error) {
        let (pub_key_any, err) = x509::parse_pkix_public_key(p)
        if err != nil {
            return (nil, err)
        }
        let (mutable ecdsa_pub, ok) = try_as<&ecdsa::PublicKey>(pub_key_any)
        if not ok {
            return (nil, fmt::errorf("unexpected key type %T", pub_key_any))
        }
        return ecdsa_pub.ecdh()
    }
    let curve_to_curve: {string: ecdh::Curve} = { "secp256r1": ecdh::p256(), "secp384r1": ecdh::p384(), "secp521r1": ecdh::p521() }
    let curve_to_key_size: {string: integer} = { "secp256r1": 32, "secp384r1": 48, "secp521r1": 66 }
    for file in (([string]) { "ecdh_secp256r1_test.json", "ecdh_secp384r1_test.json", "ecdh_secp521r1_test.json" }) {
        let mutable testdata = wycheproof::EcdhTestSchemaV1Json {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            {
                let (_, ok) = curve_to_curve[tg.curve]
                if not ok {
                    continue
                }
            }
            let curve = curve_to_curve[tg.curve]
            let key_size = curve_to_key_size[tg.curve]
            for tv in tg.tests {
                let test_name = wycheproof::test_name(file, tv)
                let tv = EcdhWycheproofTV {
                    tc_id: tv.tc_id,
                    comment: tv.comment,
                    flags: tv.flags,
                    result: tv.result,
                    public: tv.public,
                    private: tv.private,
                    shared: tv.shared,
                }
                t.run(test_name, function(mutable t: &testing::T) {
                    t.parallel()
                    run_ecdh_wycheproof_test(t, curve, key_size, flags_should_pass, tv, parse_spki_pub)
                })
            }
        }
    }
}

export function test_x25519_ecdh_wycheproof(mutable t: &testing::T) {
    let flags_should_pass: {string: boolean} = {
        "Twist": true,
        "SmallPublicKey": false,
        "LowOrderPublic": false,
        "ZeroSharedSecret": false,
        "NonCanonicalPublic": true,
        "SpecialPublicKey": true,
        "EdgeCaseMultiplication": true,
        "EdgeCaseShared": true,
        "Ktv": true,
    }
    let file = "x25519_test.json"
    let mutable testdata = wycheproof::XdhCompSchemaV1Json {}
    wycheproof::load_vector_file(t, file, &testdata)
    for tg in testdata.test_groups {
        if tg.curve != "curve25519" {
            continue
        }
        for tv in tg.tests {
            let test_name = wycheproof::test_name(file, tv)
            let tv = EcdhWycheproofTV {
                tc_id: tv.tc_id,
                comment: tv.comment,
                flags: tv.flags,
                result: tv.result,
                public: tv.public,
                private: tv.private,
                shared: tv.shared,
            }
            t.run(test_name, function(mutable t: &testing::T) {
                t.parallel()
                run_ecdh_wycheproof_test(t, ecdh::x25519(), 32, flags_should_pass, tv, ecdh::x25519().new_public_key)
            })
        }
    }
}

// EcdhWycheproofTV is a representation common to the three different schemas
// we process in this test: wycheproof.XdhCompSchemaV1Json,
// wycheproof.EcdhTestSchemaV1Json and wycheproof.EcdhEcpointTestSchemaV1Json
struct EcdhWycheproofTV {
    tc_id: integer,
    comment: string,
    flags: [string],
    result: wycheproof::Result,
    public: string,
    private: string,
    shared: string,
}

// run_ecdh_wycheproof_test runs test logic common to the three ECDH test schemas
// we process in this file.
function run_ecdh_wycheproof_test(mutable t: &testing::T, curve: ecdh::Curve, expected_key_size: integer, flags_should_pass: {string: boolean}, tv: EcdhWycheproofTV, parse_pub: ([byte]) -> (&ecdh::PublicKey, Error)) {
    t.helper()
    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, flags_should_pass)
    let (pub, mutable err) = parse_pub(wycheproof::must_decode_hex(tv.public))
    if err != nil {
        if should_pass {
            t.errorf("parsePub: %v", err)
        }
        return
    }
    let priv_bytes = wycheproof::must_decode_hex(tv.private)
    let (mutable priv, _re_0_1) = curve.new_private_key(priv_bytes)
    err = _re_0_1
    if err != nil {
        if should_pass and priv_bytes.length() == expected_key_size {
            t.errorf("NewPrivateKey: %v", err)
        }
        return
    }
    let (x, _re_1_1) = priv.ecdh(pub)
    err = _re_1_1
    if err != nil {
        if should_pass {
            t.fatalf("ECDH: %v", err)
        }
        return
    }
    let shared = wycheproof::must_decode_hex(tv.shared)
    if should_pass {
        if not bytes::equal(shared, x) {
            t.errorf("ECDH = %x, want %x", x, shared)
        }
    } else if tv.result == "invalid" {
        if bytes::equal(shared, x) {
            t.errorf("ECDH = %x, want anything else", x)
        }
    }
}
