// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build boringcrypto

// X 0.0.3 — src/crypto/tls/fipsonly/fipsonly_test.x
module fipsonly

import crypto.tls.internal.fips140tls
import testing

export function test(mutable t: &testing::T) {
    if not fips140tls::required() {
        t.fatal("fips140tls.Required() = false, must be true")
    }
}
