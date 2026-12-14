// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/rand/v2/auto_test.go
module rand_test

import math.rand.v2 as .
import testing

export function test_auto(mutable t: &testing::T) {
    let mutable out: [int64] = nil
    {
        let mutable i = 0
        while i < 10 {
            out = out.appending(int64())
            i += 1
        }
    }
    let mutable r = new(new_pcg(1, 0))
    let mutable found = 0
    {
        let mutable i = 0
        while i < 1000 {
            let x = r.int64()
            if x == out[found] {
                found += 1
                if found == out.length() {
                    t.common.fatalf("found unseeded output in Seed(1) output")
                }
            }
            i += 1
        }
    }
}
