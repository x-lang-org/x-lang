// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build cgo

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue9026.go
module cgotest

import testing
import cmd.cgo.internal.test.issue9026

function test9026(t: &testing::T) {
    issue9026::test(t)
}
