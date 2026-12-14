// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/crypto/tls/fipsonly/fipsonly_test.go
module fipsonly

import crypto.tls.internal.fips140tls
import testing

export function test(mutable t: &testing::T) {
    if not fips140tls::required() {
        t.common.fatal("fips140tls.Required() = false, must be true")
    }
}
