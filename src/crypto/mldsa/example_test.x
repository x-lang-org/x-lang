// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/mldsa/example_test.go
module mldsa_test

import crypto.mldsa
import fmt
import log

export function example() {
    let (mutable sk, mutable err) = mldsa::generate_key(mldsa::mldsa44())
    if err != nil {
        log::fatal(err)
    }
    let public_key = sk.public_key().bytes()
    fmt::printf("public key: %d bytes\n", public_key.length())
    let msg = "hello, world" as [byte]
    let mutable sig: [byte] = nil
    (sig, err) = sk.sign(nil, msg, &mldsa::Options { context: "example" })
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("signature: %d bytes\n", sig.length())
    let mutable pk: &mldsa::PublicKey = nil
    (pk, err) = mldsa::new_public_key(mldsa::mldsa44(), public_key)
    if err != nil {
        log::fatal(err)
    }
    {
        let err = mldsa::verify(pk, msg, sig, &mldsa::Options { context: "example" })
        if err != nil {
            log::fatal("invalid signature: ", err)
        }
    }
}
