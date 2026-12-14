// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/cmd/cgo/internal/test/issue8517.go
module cgotest

import testing

function test8517(mutable t: &testing::T) {
    t.common.skip("skipping windows only test")
}
