// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build fips140v1.0 || fips140v1.26

// Translated from go1.27.5 src/crypto/internal/fips140test/nistec_ordinv_fips140v1.0_test.go
module fipstest

import crypto.internal.fips140.nistec
import internal.goarch
import testing

function p256_ord_inverse(mutable t: &testing::T, mutable k: &[uint64; 4]) {
    let input = limbs_to_bytes(*k)
    let (out, err) = nistec::p256_ord_inverse(input)
    if err != nil {
        when goarch::GOARCH is {
            "amd64" | "arm64" => {
                t.common.fatal(err)
            }
            _ => {
                t.common.skip("this GOARCH didn't have P256OrdInverse in v1.0/v1.26")
            }
        }
    }
    *k = bytes_to_limbs(out)
}
