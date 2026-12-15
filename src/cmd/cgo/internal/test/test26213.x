// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build cgo

// X 0.0.1 — src/cmd/cgo/internal/test/test26213.x
module cgotest

import testing
import cmd.cgo.internal.test.issue26213

function test26213_inner(t: &testing::T) {
    issue26213::test26213(t)
}
