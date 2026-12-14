// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/test26213.go
module cgotest

import testing
import cmd.cgo.internal.test.issue26213

function test26213(t: &testing::T) {
    issue26213::test26213(t)
}
