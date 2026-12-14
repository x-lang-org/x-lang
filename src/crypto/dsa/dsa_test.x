// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/dsa/dsa_test.go
module dsa

import crypto.rand
import math.big
import testing

function test_sign_and_verify_inner(mutable t: &testing::T, i: integer, mutable priv: &PrivateKey) {
    let hashed = "testing" as [byte]
    let (r, s, err) = sign(rand::reader, priv, hashed)
    if err != nil {
        t.common.errorf("%d: error signing: %s", i, err)
        return
    }
    if not verify(&priv.public_key, hashed, r, s) {
        t.common.errorf("%d: Verify failed", i)
    }
}

function test_parameter_generation_inner(mutable t: &testing::T, sizes: ParameterSizes, l: integer, n: integer) {
    t.common.helper()
    let mutable priv = PrivateKey {}
    let mutable params = &priv.public_key.parameters
    let mutable err = generate_parameters(params, rand::reader, sizes)
    if err != nil {
        t.common.errorf("%d: %s", sizes as integer, err)
        return
    }
    if params.p.bit_len() != l {
        t.common.errorf("%d: params.BitLen got:%d want:%d", sizes as integer, params.p.bit_len(), l)
    }
    if params.q.bit_len() != n {
        t.common.errorf("%d: q.BitLen got:%d want:%d", sizes as integer, params.q.bit_len(), l)
    }
    let mutable one = &big::Int {}
    one.set_int64(1)
    let pm1 = (&big::Int {}).sub(params.p, one)
    let (quo, mutable rem) = (&big::Int {}).div_mod(pm1, params.q, &big::Int {})
    if rem.sign() != 0 {
        t.common.errorf("%d: p-1 mod q != 0", sizes as integer)
    }
    let mutable x = (&big::Int {}).exp(params.g, quo, params.p)
    if x.cmp(one) == 0 {
        t.common.errorf("%d: invalid generator", sizes as integer)
    }
    err = generate_key(&priv, rand::reader)
    if err != nil {
        t.common.errorf("error generating key: %s", err)
        return
    }
    test_sign_and_verify_inner(t, sizes as integer, &priv)
}

export function test_parameter_generation(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping parameter generation test in short mode")
    }
    test_parameter_generation_inner(t, L1024_N160, 1024, 160)
    test_parameter_generation_inner(t, L2048_N224, 2048, 224)
    test_parameter_generation_inner(t, L2048_N256, 2048, 256)
    test_parameter_generation_inner(t, L3072_N256, 3072, 256)
}

function from_hex(s: string) -> &big::Int {
    let (result, ok) = (&big::Int {}).set_string(s, 16)
    if not ok {
        panic(s)
    }
    return result
}

export function test_sign_and_verify(t: &testing::T) {
    let mutable priv = PrivateKey { public_key: PublicKey { parameters: Parameters { p: from_hex("A9B5B793FB4785793D246BAE77E8FF63CA52F442DA763C440259919FE1BC1D6065A9350637A04F75A2F039401D49F08E066C4D275A5A65DA5684BC563C14289D7AB8A67163BFBF79D85972619AD2CFF55AB0EE77A9002B0EF96293BDD0F42685EBB2C66C327079F6C98000FBCB79AACDE1BC6F9D5C7B1A97E3D9D54ED7951FEF"), q: from_hex("E1D3391245933D68A0714ED34BBCB7A1F422B9C1"), g: from_hex("634364FC25248933D01D1993ECABD0657CC0CB2CEED7ED2E3E8AECDFCDC4A25C3B15E9E3B163ACA2984B5539181F3EFF1A5E8903D71D5B95DA4F27202B77D2C44B430BB53741A8D59A8F86887525C9F2A6A5980A195EAA7F2FF910064301DEF89D3AA213E1FAC7768D89365318E370AF54A112EFBA9246D9158386BA1B4EEFDA") }, y: from_hex("32969E5780CFE1C849A1C276D7AEB4F38A23B591739AA2FE197349AEEBD31366AEE5EB7E6C6DDB7C57D02432B30DB5AA66D9884299FAA72568944E4EEDC92EA3FBC6F39F53412FBCC563208F7C15B737AC8910DBC2D9C9B8C001E72FDC40EB694AB1F06A5A2DBD18D9E36C66F31F566742F11EC0A52E9F7B89355C02FB5D32D2") }, x: from_hex("5078D4D29795CBE76D3AACFE48C9AF0BCDBEE91A") }
    test_sign_and_verify_inner(t, 0, &priv)
}

export function test_sign_and_verify_with_bad_public_key(mutable t: &testing::T) {
    let mutable pub = PublicKey { parameters: Parameters { p: from_hex("A9B5B793FB4785793D246BAE77E8FF63CA52F442DA763C440259919FE1BC1D6065A9350637A04F75A2F039401D49F08E066C4D275A5A65DA5684BC563C14289D7AB8A67163BFBF79D85972619AD2CFF55AB0EE77A9002B0EF96293BDD0F42685EBB2C66C327079F6C98000FBCB79AACDE1BC6F9D5C7B1A97E3D9D54ED7951FEF"), q: from_hex("FA"), g: from_hex("634364FC25248933D01D1993ECABD0657CC0CB2CEED7ED2E3E8AECDFCDC4A25C3B15E9E3B163ACA2984B5539181F3EFF1A5E8903D71D5B95DA4F27202B77D2C44B430BB53741A8D59A8F86887525C9F2A6A5980A195EAA7F2FF910064301DEF89D3AA213E1FAC7768D89365318E370AF54A112EFBA9246D9158386BA1B4EEFDA") }, y: from_hex("32969E5780CFE1C849A1C276D7AEB4F38A23B591739AA2FE197349AEEBD31366AEE5EB7E6C6DDB7C57D02432B30DB5AA66D9884299FAA72568944E4EEDC92EA3FBC6F39F53412FBCC563208F7C15B737AC8910DBC2D9C9B8C001E72FDC40EB694AB1F06A5A2DBD18D9E36C66F31F566742F11EC0A52E9F7B89355C02FB5D32D2") }
    if verify(&pub, "testing" as [byte], from_hex("2"), from_hex("4")) {
        t.common.errorf("Verify unexpected success with non-existent mod inverse of Q")
    }
}

export function test_signing_with_degenerate_keys(mutable t: &testing::T) {
    let bad_keys: [struct { p: string, q: string, g: string, y: string, x: string }] = [struct { p: string, q: string, g: string, y: string, x: string } { p: "00", q: "01", g: "00", y: "00", x: "00" }, struct { p: string, q: string, g: string, y: string, x: string } { p: "01", q: "ff", g: "00", y: "00", x: "00" }]
    for (i, test) in bad_keys {
        let mutable priv = PrivateKey { public_key: PublicKey { parameters: Parameters { p: from_hex(test.p), q: from_hex(test.q), g: from_hex(test.g) }, y: from_hex(test.y) }, x: from_hex(test.x) }
        let hashed = "testing" as [byte]
        {
            let (_, _, err) = sign(rand::reader, &priv, hashed)
            if err == nil {
                t.common.errorf("#%d: unexpected success", i)
            }
        }
    }
}
