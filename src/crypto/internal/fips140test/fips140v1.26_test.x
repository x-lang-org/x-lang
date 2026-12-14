// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/internal/fips140test/fips140v1.26_test.go
module fipstest

import crypto.internal.fips140.mldsa
import testing

function fips140v126_conditionals() {
    let k_mldsa = mldsa::generate_key44()
    mldsa::sign_deterministic(k_mldsa, ([byte])::with_length(32), "")
}

function test_fips140v126(mutable t: &testing::T, plaintext: [byte]) {
    t.run("ML-DSA KeyGen, SigGen, SigVer", function(mutable t: &testing::T) {
        ensure_service_indicator(t)
        let mutable k = mldsa::generate_key44()
        let (sig, mutable err) = mldsa::sign_deterministic(k, plaintext, "")
        fatal_if_err(t, err)
        t.common.logf("ML-DSA signature: %x", sig)
        err = mldsa::verify(k.public_key(), plaintext, sig, "")
        fatal_if_err(t, err)
    })
}
