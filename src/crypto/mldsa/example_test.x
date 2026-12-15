// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !fips140v1.0

// X 0.0.3 — src/crypto/mldsa/example_test.x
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
    let (sig, _re_0_1) = sk.sign(nil, msg, &mldsa::Options { context: "example" })
    err = _re_0_1
    if err != nil {
        log::fatal(err)
    }
    fmt::printf("signature: %d bytes\n", sig.length())
    let (pk, _re_1_1) = mldsa::new_public_key(mldsa::mldsa44(), public_key)
    err = _re_1_1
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
