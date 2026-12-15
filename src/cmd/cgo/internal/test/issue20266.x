// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20266: use -I with a relative path.

// X 0.0.1 — src/cmd/cgo/internal/test/issue20266.x
module cgotest

import "C" as c
import testing

function test20266_inner(mutable t: &testing::T) {
    {
        let got = c::issue20266
        let want = 20266
        if got != want {
            t.errorf("got %d, want %d", got, want)
        }
    }
}
