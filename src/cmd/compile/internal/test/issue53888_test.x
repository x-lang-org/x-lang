// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !race && !asan && !msan

// Translated from go1.27.5 src/cmd/compile/internal/test/issue53888_test.go
module test

import internal.testenv
import testing

export function test_append_of_make(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    {
        let mutable n = 32
        while n < 33 {
            let mutable b = ([byte])::with_length(n)
            let f = function() {
                b = b[..<0].extend(([byte])::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, f)
                if n > 0 {
                    t.common.errorf("got %f allocs, want 0", n)
                }
            }
            type S = [byte]
            let mutable s = S::with_length(n)
            let g = function() {
                s = s[..<0].extend(S::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, g)
                if n > 0 {
                    t.common.errorf("got %f allocs, want 0", n)
                }
            }
            let h = function() {
                s = s[..<0].extend(([byte])::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, h)
                if n > 0 {
                    t.common.errorf("got %f allocs, want 0", n)
                }
            }
            let i = function() {
                b = b[..<0].extend(S::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, i)
                if n > 0 {
                    t.common.errorf("got %f allocs, want 0", n)
                }
            }
            n += 1
        }
    }
}
