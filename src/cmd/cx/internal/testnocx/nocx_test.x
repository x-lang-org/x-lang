// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/cx/internal/testnocx/nocx_test.x
module nocx

import testing

export function test_nop(mutable t: &testing::T) {
    let i = no_cx()
    if i != 42 {
        t.errorf("got %d, want %d", i, 42)
    }
}
