// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/cryptotest/allocations.go
module cryptotest

import crypto.internal.boring
import internal.asan
import internal.msan
import internal.race
import internal.testenv
import runtime
import testing

// skip_test_allocations skips the test if there are any factors that interfere
// with allocation optimizations.
export function skip_test_allocations(mutable t: &testing::T) {
    if boring::ENABLED {
        t.common.skip("skipping allocations test with BoringCrypto")
    }
    if race::ENABLED or msan::ENABLED or asan::ENABLED {
        t.common.skip("skipping allocations test with sanitizers")
    }
    if runtime::GOOS == "plan9" {
        t.common.skip("skipping allocations test on plan9")
    }
    if runtime::GOARCH == "s390x" {
        t.common.skip("skipping allocations test on s390x")
    }
    testenv::skip_if_optimization_off(t)
}
