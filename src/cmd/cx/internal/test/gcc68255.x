// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cx

// X 0.0.3 — src/cmd/cx/internal/test/gcc68255.x
module cxtest

import testing
import cmd.cx.internal.test.gcc68255

function test_gcc68255_inner(mutable t: &testing::T) {
    if not gcc68255::f() {
        t.error("C global variable was not initialized")
    }
}
