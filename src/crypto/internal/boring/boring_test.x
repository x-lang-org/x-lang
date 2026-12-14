// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Most functionality in this package is tested by replacing existing code
// and inheriting that code's tests.

// Translated from go1.27.5 src/crypto/internal/boring/boring_test.go
module boring

import testing

// Test that func init does not panic.
export function test_init(t: &testing::T) {
}

// Test that Unreachable panics.
export function test_unreachable(mutable t: &testing::T) {
    defer function() {
        if ENABLED {
            {
                let err = recover()
                if err == nil {
                    t.common.fatal("expected Unreachable to panic")
                }
            }
        } else {
            {
                let err = recover()
                if err != nil {
                    t.common.fatalf("expected Unreachable to be a no-op")
                }
            }
        }
    }()
    unreachable()
}

// Test that UnreachableExceptTests does not panic (this is a test).
export function test_unreachable_except_tests(t: &testing::T) {
    unreachable_except_tests()
}
