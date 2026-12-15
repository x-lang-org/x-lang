// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.3 — src/cmd/cx/internal/test/issue8517.x
module cxtest

import testing

function test8517_inner(mutable t: &testing::T) {
    t.skip("skipping windows only test")
}
