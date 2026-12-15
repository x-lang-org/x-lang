// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/cmd/cx/internal/test/test26213.x
module cxtest

import testing
import cmd.cx.internal.test.issue26213

function test26213_inner(t: &testing::T) {
    issue26213::test26213(t)
}
