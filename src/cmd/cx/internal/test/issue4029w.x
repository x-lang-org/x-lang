// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows || static || (darwin && internal)

// X 0.0.3 — src/cmd/cx/internal/test/issue4029w.x
module cxtest

import testing

function test4029_inner(t: &testing::T) {
}
