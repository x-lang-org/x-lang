// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Issue 20266: use -I with a relative path.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue20266.go
module cgotest

import "C" as c
import testing

function test20266(mutable t: &testing::T) {
    {
        let got = c::issue20266
        let want = 20266
        if got != want {
            t.common.errorf("got %d, want %d", got, want)
        }
    }
}
