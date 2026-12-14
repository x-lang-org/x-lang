// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdsa/example_test.go
module ecdsa_test

import crypto.ecdsa
import crypto.elliptic
import crypto.rand
import crypto.sha256
import fmt

export function example() {
    let (mutable private_key, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        panic(err)
    }
    let msg = "hello, world"
    let hash = sha256::sum256(msg as [byte])
    let mutable sig: [byte] = nil
    (sig, err) = ecdsa::sign_asn1(rand::reader, private_key, hash[..])
    if err != nil {
        panic(err)
    }
    fmt::printf("signature: %x\n", sig)
    let valid = ecdsa::verify_asn1(&private_key.public_key, hash[..], sig)
    fmt::println("signature verified:", valid)
}
