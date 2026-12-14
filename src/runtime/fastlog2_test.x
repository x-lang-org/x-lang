// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/fastlog2_test.go
module runtime_test

import math
import runtime
import testing
import unsafe as _

//go:linkname test_fast_log2 runtime.TestFastLog2
export function test_fast_log2(mutable t: &testing::T) {
    // Compute the euclidean distance between math.Log2 and the FastLog2
    // implementation over the range of interest for heap sampling.
    const RANDOM_BIT_COUNT = 26
    let mutable e: float = 0.0
    let mutable inc = 1
    if testing::short() {
        inc = 1 << 16
    }
    {
        let mutable i = 1
        while i < 1 << RANDOM_BIT_COUNT {
            let l = math::log2(i as float)
            let fl = runtime::fastlog2(i as float)
            let d = l - fl
            e += d * d
            i += inc
        }
    }
    e = math::sqrt(e)
    if e > 1.0 {
        t.fatalf("imprecision on fastlog2 implementation, want <=1.0, got %f", e)
    }
}
