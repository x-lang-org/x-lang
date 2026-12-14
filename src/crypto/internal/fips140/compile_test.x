// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140/compile_test.go
module fips140_test

import crypto.internal.fips140
import slices
import testing

function want_literals() -> ([fips140::TestType], [fips140::TestType2]) {
    let mutable a: [fips140::TestType] = nil
    let mutable b: [fips140::TestType2] = nil
    a = a.appending(fips140::TestType { a: "a", b: "", c: "" })
    a = a.appending(fips140::TestType { a: "a", b: fips140::dynamic_string(), c: "" })
    b = b.appending(fips140::TestType2 { a: "a", b: "", c: "", d: "", e: "" })
    b = b.appending(fips140::TestType2 { a: "a", b: fips140::dynamic_string(), c: "", d: "d", e: fips140::dynamic_string() })
    return (a, b)
}

export function test_compile(mutable t: &testing::T) {
    let (want_a, want_b) = want_literals()
    let (got_a, got_b) = fips140::literals()
    if not slices::equal(got_a, want_a) {
        t.errorf("FIPS and non-FIPS mode produce different results: want %q, got %q", want_a, got_a)
    }
    if not slices::equal(got_b, want_b) {
        t.errorf("FIPS and non-FIPS mode produce different results: want %q, got %q", want_b, got_b)
    }
}
