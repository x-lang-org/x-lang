// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/drbg/rand_test.go
module drbg

import crypto.internal.fips140
import testing

export function benchmark_dbrg(mutable b: &testing::B) {
    let old = fips140::enabled
    defer function() {
        fips140::enabled = old
    }()
    fips140::enabled = true
    const N = 64
    b.set_bytes(N)
    b.run_parallel(function(mutable pb: &testing::PB) {
        let buf = ([byte])::with_length(N)
        while pb.next() {
            read(buf)
        }
    })
}
