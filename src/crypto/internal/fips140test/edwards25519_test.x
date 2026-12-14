// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/edwards25519_test.go
module fipstest

import crypto.internal.cryptotest
import crypto.internal.fips140.edwards25519 as .
import testing

let mutable test_allocations_sink: byte = 0

export function test_edwards25519_allocations(mutable t: &testing::T) {
    cryptotest::skip_test_allocations(t)
    {
        let allocs = testing::allocs_per_run(100, function() {
            let mutable p = new_identity_point()
            p.add(p, new_generator_point())
            let mutable s = new_scalar()
            test_allocations_sink ^= s.bytes()[0]
            test_allocations_sink ^= p.bytes()[0]
        })
        if allocs > 0 {
            t.common.errorf("expected zero allocations, got %0.1v", allocs)
        }
    }
}
