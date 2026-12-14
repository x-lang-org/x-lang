// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows || static || (darwin && internal)

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue4029w.go
module cgotest

import testing

function test4029(t: &testing::T) {
}
