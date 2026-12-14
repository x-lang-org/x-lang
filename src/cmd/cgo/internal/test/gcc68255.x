// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/gcc68255.go
module cgotest

import testing
import cmd.cgo.internal.test.gcc68255

function test_gcc68255(mutable t: &testing::T) {
    if not gcc68255::f() {
        t.common.error("C global variable was not initialized")
    }
}
