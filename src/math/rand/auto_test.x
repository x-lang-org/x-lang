// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/math/rand/auto_test.x
module rand_test

import math.rand as .
import testing

export function test_auto(mutable t: &testing::T) {
    let mutable out: [int64] = nil
    {
        let mutable i = 0
        while i < 10 {
            out = out.appending(int63())
            i += 1
        }
    }
    seed(1)
    let mutable found = 0
    {
        let mutable i = 0
        while i < 1000 {
            let x = int63()
            if x == out[found] {
                found += 1
                if found == out.length() {
                    t.fatalf("found unseeded output in Seed(1) output")
                }
            }
            i += 1
        }
    }
}
