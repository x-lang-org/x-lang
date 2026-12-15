// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/crypto/internal/fips140/ecdh/order_test.x
module ecdh

import bytes
import crypto.elliptic
import testing

export function test_orders(mutable t: &testing::T) {
    if not bytes::equal(elliptic::p224().params().n.bytes(), p224().n) {
        t.errorf("P-224 order mismatch")
    }
    if not bytes::equal(elliptic::p256().params().n.bytes(), p256().n) {
        t.errorf("P-256 order mismatch")
    }
    if not bytes::equal(elliptic::p384().params().n.bytes(), p384().n) {
        t.errorf("P-384 order mismatch")
    }
    if not bytes::equal(elliptic::p521().params().n.bytes(), p521().n) {
        t.errorf("P-521 order mismatch")
    }
}
