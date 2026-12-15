// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/runtime/float_test.x
module runtime_test

import testing

export function test_issue48807(mutable t: &testing::T) {
    for i in (([uint64]) { 0x8234508000000001, (1 << 56) + (1 << 32) + 1 }) {
        let got = i as float32
        let dontwant = i as float as float32
        if got == dontwant {
            t.errorf("direct float32 conversion doesn't work: arg=%x got=%x dontwant=%x", i, got, dontwant)
        }
    }
}
