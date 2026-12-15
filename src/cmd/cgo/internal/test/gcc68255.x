// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — src/cmd/cgo/internal/test/gcc68255.x
module cgotest

import testing
import cmd.cgo.internal.test.gcc68255

function test_gcc68255_inner(mutable t: &testing::T) {
    if not gcc68255::f() {
        t.error("C global variable was not initialized")
    }
}
