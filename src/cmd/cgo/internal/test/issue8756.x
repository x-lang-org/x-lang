// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue8756.go
module cgotest

import "C" as c
import testing
import cmd.cgo.internal.test.issue8756

function test8756(t: &testing::T) {
    issue8756::pow()
    c::pow(1, 2)
}
