// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !windows

// X 0.0.1 — src/cmd/cgo/internal/test/issue42018.x
module cgotest

import testing

function test42018_inner(mutable t: &testing::T) {
    t.skip("skipping Windows-only test")
}
