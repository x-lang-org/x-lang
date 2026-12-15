// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !race && !asan && !msan

// X 0.0.1 — src/cmd/compile/internal/test/issue53888_test.x
module test

import internal.testenv
import testing

export function test_append_of_make(mutable t: &testing::T) {
    testenv::skip_if_optimization_off(t)
    {
        let mutable n_iter_0 = 32
        while n_iter_0 < 33 {
            let mutable n = n_iter_0
            let mutable b = ([byte])::with_length(n)
            let f = function() {
                b = b[..<0].extend(([byte])::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, f)
                if n > 0 {
                    t.errorf("got %f allocs, want 0", n)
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
                    t.errorf("got %f allocs, want 0", n)
                }
            }
            let h = function() {
                s = s[..<0].extend(([byte])::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, h)
                if n > 0 {
                    t.errorf("got %f allocs, want 0", n)
                }
            }
            let i = function() {
                b = b[..<0].extend(S::with_length(n))
            }
            {
                let n = testing::allocs_per_run(10, i)
                if n > 0 {
                    t.errorf("got %f allocs, want 0", n)
                }
            }
            n_iter_0 += 1
        }
    }
}
