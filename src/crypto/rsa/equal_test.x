// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/rsa/equal_test.go
module rsa_test

import crypto
import crypto.rsa
import crypto.x509
import testing

export function test_equal(mutable t: &testing::T) {
    t.setenv("GODEBUG", "rsa1024min=0")
    let mutable private = test512_key
    let mutable public = &private.public_key
    if not public.equal(public) {
        t.common.errorf("public key is not equal to itself: %v", public)
    }
    if not public.equal(assert_as<&rsa::PublicKey>((private as crypto::Signer).public())) {
        t.common.errorf("private.Public() is not Equal to public: %v", public)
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
    let mutable other = test512_key_two
    if public.equal(other.public()) {
        t.common.errorf("different public keys are Equal")
    }
    if private.equal(other) {
        t.common.errorf("different private keys are Equal")
    }
    let mutable no_precomp = *private
    no_precomp.precomputed = rsa::PrecomputedValues {}
    if not private.equal(&no_precomp) {
        t.common.errorf("private key with no precomputation is not equal to itself: %v", private)
    }
}
