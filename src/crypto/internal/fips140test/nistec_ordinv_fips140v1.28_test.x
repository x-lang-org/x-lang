// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !(fips140v1.0 || fips140v1.26)

// X 0.0.3 — src/crypto/internal/fips140test/nistec_ordinv_fips140v1.28_test.x
module fipstest

import crypto.internal.fips140.nistec
import testing

function p256_ord_inverse(t: &testing::T, k: &[uint64; 4]) {
    nistec::p256_ord_inverse(k)
}
