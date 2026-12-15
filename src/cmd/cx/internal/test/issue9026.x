// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/cmd/cx/internal/test/issue9026.x
module cxtest

import testing
import cmd.cx.internal.test.issue9026

function test9026_inner(t: &testing::T) {
    issue9026::test(t)
}
