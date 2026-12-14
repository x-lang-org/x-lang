// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/testnocgo/nocgo_test.go
module nocgo

import testing

export function test_nop(mutable t: &testing::T) {
    let i = no_cgo()
    if i != 42 {
        t.common.errorf("got %d, want %d", i, 42)
    }
}
