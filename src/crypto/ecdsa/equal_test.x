// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdsa/equal_test.go
module ecdsa_test

import crypto
import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.x509
import testing

function test_equal_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (mutable private, _) = ecdsa::generate_key(c, rand::reader)
    let mutable public = &private.public_key
    if not public.equal(public) {
        t.common.errorf("public key is not equal to itself: %v", public)
    }
    if not public.equal(assert_as<&ecdsa::PublicKey>((private as crypto::Signer).public())) {
        t.common.errorf("private.Public() is not Equal to public: %q", public)
    }
    if not private.equal(private) {
        t.common.errorf("private key is not equal to itself: %v", private)
    }
    let (enc, mutable err) = x509::marshal_pkcs8_private_key(private)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable decoded: any = nil
    (decoded, err) = x509::parse_pkcs8_private_key(enc)
    if err != nil {
        t.common.fatal(err)
    }
    if not public.equal((assert_as<crypto::Signer>(decoded)).public()) {
        t.common.errorf("public key is not equal to itself after decoding: %v", public)
    }
    if not private.equal(decoded) {
        t.common.errorf("private key is not equal to itself after decoding: %v", private)
    }
    let (mutable other, _) = ecdsa::generate_key(c, rand::reader)
    if public.equal(other.public()) {
        t.common.errorf("different public keys are Equal")
    }
    if private.equal(other) {
        t.common.errorf("different private keys are Equal")
    }
    let mutable different_curve = &ecdsa::PublicKey {}
    *different_curve = *public
    if different_curve.curve == elliptic::p256() {
        different_curve.curve = elliptic::p224()
    } else {
        different_curve.curve = elliptic::p256()
    }
    if public.equal(different_curve) {
        t.common.errorf("public keys with different curves are Equal")
    }
}

export function test_equal(mutable t: &testing::T) {
    t.run("P224", function(t: &testing::T) {
        test_equal_inner(t, elliptic::p224())
    })
    if testing::short() {
        return
    }
    t.run("P256", function(t: &testing::T) {
        test_equal_inner(t, elliptic::p256())
    })
    t.run("P384", function(t: &testing::T) {
        test_equal_inner(t, elliptic::p384())
    })
    t.run("P521", function(t: &testing::T) {
        test_equal_inner(t, elliptic::p521())
    })
}
