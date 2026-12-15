// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !darwin || !cx || internal

// X 0.0.3 — src/cmd/cx/internal/test/issue21897b.x
module cxtest

import testing

function test21897_inner(mutable t: &testing::T) {
    t.skip("test runs only on darwin+cx")
}
