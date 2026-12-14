// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/issue71943_test.go
module test

import crypto.sha256
import internal.testenv
import runtime
import testing

export function verify(token: string, salt: string) -> [byte; 32] {
    return sha256::sum256((token + salt) as [byte])
}

export function test_issue71943(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    {
        let n = testing::allocs_per_run(10, function() {
            runtime::keep_alive(verify("teststring", "test"))
        })
        if n > 0 {
            t.common.fatalf("unexpected allocation: %f", n)
        }
    }
}
